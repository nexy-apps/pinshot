import AppKit
import AVFoundation
import Combine

/// 録画を浮かせて、くり返し再生する窓（画像を浮かせるのと同じく、ほかのウィンドウより前に出す）。
/// 見た目は浮かせた画像にそろえる：動画の左上の外側に閉じるボタン（×）、動画の下に操作バー（黒い半透明の台）。
/// 操作バーから、再生・一時停止・好きな所へ動かす・音を出す、コピー（ファイルとして貼り付けられる）・GIF にして上げて共有リンクをコピー、
/// MP4 で保存・GIF で保存・Finder で表示、ができる（並びは浮かせた画像の操作バーにそろえる）
@MainActor
final class RecordingPlayer: NSObject, NSWindowDelegate {
    /// 開いている窓（閉じたら手放す）
    private static var players: [RecordingPlayer] = []

    /// 浮かせて再生している録画（古い録画を削除するときに、再生中のものは残す）
    static var openURLs: Set<URL> { Set(players.map { $0.model.url.standardizedFileURL }) }

    /// url の録画を浮かせていれば、その窓を前に出す（出したら true）
    static func bringToFront(url: URL) -> Bool {
        let standardized = url.standardizedFileURL
        guard let player = players.first(where: { $0.model.url.standardizedFileURL == standardized }) else { return false }
        player.panel.makeKeyAndOrderFront(nil)
        return true
    }

    /// url の録画を浮かせている窓を閉じる（履歴から録画を削除するとき）
    static func close(url: URL) {
        let standardized = url.standardizedFileURL
        players.filter { $0.model.url.standardizedFileURL == standardized }.forEach { $0.panel.close() }
    }

    /// すべての窓を閉じる（録画をすべて削除するとき）
    static func closeAll() {
        players.forEach { $0.panel.close() }
    }

    private let panel: OverlayPanel
    private let model: RecordingPlayerModel

    /// url の録画を、録画した範囲 around のあたりに浮かせる（大きいときは画面の 7 割に縮める）。
    /// copiesToClipboard なら、録画のファイルをクリップボードにも入れる（設定の「撮ったら（録画は止めたら）、クリップボードにもコピーする」）
    static func show(url: URL, pointSize: CGSize, around rect: NSRect, on screen: NSScreen?, copiesToClipboard: Bool = false) {
        let player = RecordingPlayer(url: url, pointSize: pointSize, around: rect, on: screen)
        players.append(player)
        player.panel.makeKeyAndOrderFront(nil)
        if copiesToClipboard { player.model.copy() }
    }

    private init(url: URL, pointSize: CGSize, around rect: NSRect, on screen: NSScreen?) {
        model = RecordingPlayerModel(url: url)
        let visible = (screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let zoom = min(1, visible.width * 0.7 / max(pointSize.width, 1), visible.height * 0.7 / max(pointSize.height, 1))
        let videoSize = NSSize(width: pointSize.width * zoom, height: pointSize.height * zoom)
        // 窓の大きさは中身（動画・閉じるボタンの分の余白・操作バー）から決める（窓の背景は透明で、何もない所のクリックは下に通る）
        let hosting = FirstMouseHostingView(rootView: RecordingPlayerView(model: model, videoSize: videoSize))
        let size = hosting.fittingSize
        // 動画を録画した範囲の真ん中に合わせる（閉じるボタンの分の余白を除いて考える）
        let videoCenter = NSPoint(x: rect.midX, y: rect.midY)
        var origin = NSPoint(
            x: videoCenter.x - size.width / 2,
            y: videoCenter.y - (size.height - RecordingPlayerView.closeInset) + videoSize.height / 2
        )
        origin.x = min(max(origin.x, visible.minX + 8), visible.maxX - size.width - 8)
        origin.y = min(max(origin.y, visible.minY + 8), visible.maxY - size.height - 8)

        panel = OverlayPanel(contentRect: NSRect(origin: origin, size: size), level: AppSettings.shared.alwaysOnTop ? .floating : .normal, hasShadow: false)
        super.init()
        model.close = { [weak self] in self?.panel.close() }
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.autoresizingMask = [.width, .height]
        panel.contentView = hosting
        panel.delegate = self
    }

    func windowWillClose(_ notification: Notification) {
        model.stop()
        Self.players.removeAll { $0 === self }
    }
}

/// 録画の窓の状態（再生・GIF を作っている途中・知らせ）
@MainActor
final class RecordingPlayerModel: ObservableObject {
    let url: URL
    let player: AVQueuePlayer
    private let looper: AVPlayerLooper
    /// 再生しているか（開いたらすぐ再生し、最後まで行ったら頭に戻ってくり返す）
    @Published private(set) var isPlaying = true
    /// いまの位置と、録画の長さ（秒）
    @Published private(set) var currentTime: Double = 0
    @Published private(set) var duration: Double = 0
    /// 録画に音が入っているか（読み込んでから決める。入っていなければ、音のボタンは押せない）
    @Published private(set) var hasAudio = false
    /// 音を消しているか（開いたらすぐ再生するので、初めは消しておく）
    @Published private(set) var isMuted = true
    /// GIF を作っている途中の進み具合（0〜1。作っていなければ nil）
    @Published private(set) var gifProgress: Double?
    /// GIF にして上げている途中か（終わるまで、上げるボタンは押せない）
    @Published private(set) var isUploading = false
    /// クリップボードに入れる GIF を作っている途中か
    @Published private(set) var isCopyingGIF = false
    /// GIF を作っている途中か（コピー・保存の競合を防ぐ）
    var isMakingGIF: Bool { isCopyingGIF || gifProgress != nil }
    /// 操作したあとの短い知らせ
    @Published private(set) var notice: String?
    /// 動画にマウスを乗せているか（乗せている間は、浮かせた画像と同じく細い白い枠を出す）
    @Published var isHoveringVideo = false
    var close: () -> Void = {}
    private var exportTask: Task<Void, Never>?
    private var noticeTask: Task<Void, Never>?
    private var timeObserver: Any?
    private var statusObserver: AnyCancellable?
    /// 位置のつまみを動かしている間（いまの位置を、再生の位置で上書きしない）
    private var isScrubbing = false
    /// つまみを動かし始めたときに再生していたか（離したら、再生に戻す）
    private var resumesAfterScrub = false

    init(url: URL) {
        self.url = url
        let item = AVPlayerItem(url: url)
        player = AVQueuePlayer()
        player.isMuted = true
        looper = AVPlayerLooper(player: player, templateItem: item)
        // 再生している位置を、操作バーの時間とつまみに出す（1 秒に 20 回）
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 20), queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self, !self.isScrubbing else { return }
                self.currentTime = time.seconds.isFinite ? max(0, time.seconds) : 0
            }
        }
        statusObserver = player.publisher(for: \.timeControlStatus)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] status in self?.isPlaying = status != .paused }
        Task { [weak self] in
            let asset = AVURLAsset(url: url)
            let hasAudio = (try? await asset.loadTracks(withMediaType: .audio).isEmpty == false) ?? false
            self?.hasAudio = hasAudio
            let duration = try? await asset.load(.duration)
            guard let seconds = duration?.seconds, seconds.isFinite else { return }
            self?.duration = seconds
        }
        player.play()
    }

    // MARK: - 再生

    /// 再生・一時停止を切り替える
    func togglePlay() {
        if isPlaying { player.pause() } else { player.play() }
    }

    /// 音を出す・消すを切り替える
    func toggleMute() {
        guard hasAudio else { return }
        isMuted.toggle()
        player.isMuted = isMuted
    }

    /// 位置のつまみを動かし始めた（動かしている間は止めておく）
    func beginScrub() {
        isScrubbing = true
        resumesAfterScrub = isPlaying
        player.pause()
    }

    /// seconds の位置を出す（つまみを動かしている間、動かすたびに呼ぶ）
    func scrub(to seconds: Double) {
        currentTime = seconds
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    /// 位置のつまみを離した（動かし始める前に再生していたら、再生に戻す）
    func endScrub() {
        isScrubbing = false
        if resumesAfterScrub { player.play() }
    }

    /// 窓を閉じたとき（再生・GIF 作り・位置の見張りを止める）
    func stop() {
        player.pause()
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        timeObserver = nil
        statusObserver = nil
        exportTask?.cancel()
        exportTask = nil
        noticeTask?.cancel()
        noticeTask = nil
    }

    /// 動画（MP4）を、ファイルとしてクリップボードに入れる（Finder・チャットなどに貼り付けられる）
    func copy() {
        RecordingActions.copyFiles([url])
        show(String(localized: "動画（MP4）をコピーしました"))
    }

    /// GIF を作って、クリップボードに入れる（GIF の画像としても、ファイルとしても貼り付けられる。同じ録画の GIF は作り直さない）
    func copyGIF() {
        guard !isMakingGIF else { return }
        isCopyingGIF = true
        show(RecordingRules.gifMakingText(), sticky: true)
        exportTask = RecordingActions.copyGIF(
            url,
            progress: { [weak self] value in self?.show(RecordingRules.gifMakingText(progress: value), sticky: true) },
            done: { [weak self] copied in
                self?.isCopyingGIF = false
                self?.exportTask = nil
                self?.show(copied ? String(localized: "GIF をコピーしました") : String(localized: "GIF をコピーできませんでした"))
            }
        )
    }

    func saveMovie() {
        RecordingActions.saveMovie(url) { [weak self] in self?.show(String(localized: "保存しました")) }
    }

    /// GIF を作って保存する（作っている間は、進み具合を出す）
    func saveGIF() {
        guard !isMakingGIF else { return }
        gifProgress = 0
        show(RecordingRules.gifMakingText(), sticky: true)
        exportTask = RecordingActions.saveGIF(
            url,
            progress: { [weak self] value in
                self?.gifProgress = value
                self?.show(RecordingRules.gifMakingText(progress: value), sticky: true)
            },
            finished: { [weak self] succeeded in
                self?.gifProgress = nil
                self?.exportTask = nil
                if succeeded {
                    if AppSettings.shared.saveMode == .ask {
                        self?.show(String(localized: "GIF を作りました（保存先を選んでください）"))
                    }
                } else {
                    self?.clearNotice()
                }
            },
            onSaved: { [weak self] in self?.show(String(localized: "GIF を保存しました")) }
        )
    }

    /// GIF にして上げ、共有リンクをコピーする（上げる先は設定の「共有」）。
    /// 大きすぎたら小さくして作り直す・上げられなかったら知らせるのは、UploadCenter が行う
    func uploadGIF() {
        guard !isUploading else { return }
        isUploading = true
        UploadCenter.shared.shareGIF(fromMovieAt: url) { [weak self] status in
            guard let self else { return }
            self.show(status.displayText, sticky: status.isWorking)
            if !status.isWorking { self.isUploading = false }
        }
    }

    func revealInFinder() {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    /// 履歴のウィンドウの「録画」を開き、この録画を選ぶ（浮かせた画像の操作バーの「履歴」と同じ考え方）
    func openHistory() {
        CaptureHistoryWindowController.shared.show(tab: .recordings, selectingRecording: url)
    }

    /// 右クリックのメニュー（操作バーと同じ操作を、同じまとまりで並べる）
    func makeContextMenu() -> NSMenu {
        let symbol = MenuEntry.symbol
        let audioEntry: MenuEntry = hasAudio
            ? .item(title: isMuted ? String(localized: "音を出す") : String(localized: "音を消す"), image: symbol(isMuted ? "speaker.wave.2" : "speaker.slash")) { [weak self] in self?.toggleMute() }
            : .disabled(title: String(localized: "この録画には音声が含まれていません"))
        let destName = UploadDestinations.currentName
        // 上げてあれば、作り直さずに前のリンクをコピーする（UploadCenter.shareGIF）ので、そう書く
        let uploaded = UploadHistory.shared.latestEntryForCurrentDestination(forSource: url.lastPathComponent) != nil
        let uploadTitle: String
        if let destName {
            uploadTitle = uploaded
                ? String(localized: "\(destName) にアップロード済みの GIF のリンクをコピー")
                : String(localized: "GIF にして \(destName) にアップロードし、リンクをコピー")
        } else {
            uploadTitle = String(localized: "GIF にしてアップロードし、リンクをコピー")
        }
        let shareHeader = destName.map { String(localized: "共有リンク（\($0)）") } ?? String(localized: "共有リンク（1 つ）", defaultValue: "共有リンク")
        return PopupMenu.makeMenu([
            .item(title: isPlaying ? String(localized: "一時停止") : String(localized: "再生"), image: symbol(isPlaying ? "pause" : "play")) { [weak self] in self?.togglePlay() },
            audioEntry,
            .separator,
            // 録画そのものをクリップボードに入れる（MP4・GIF）と、上げて作る共有リンクを、見出しで分ける
            .header(String(localized: "クリップボードにコピー")),
            .item(title: String(localized: "動画（MP4）をコピー"), image: symbol("film")) { [weak self] in self?.copy() },
            isCopyingGIF
                ? .disabled(title: String(localized: "GIF をコピー（作成中…）"))
                : isMakingGIF
                    ? .disabled(title: String(localized: "GIF をコピー"))
                    : .item(title: String(localized: "GIF をコピー"), image: symbol("photo.on.rectangle")) { [weak self] in self?.copyGIF() },
            .separator,
            .header(shareHeader),
            isUploading
                ? .disabled(title: String(localized: "\(uploadTitle)（アップロード中…）"))
                : .item(title: uploadTitle, image: symbol("link")) { [weak self] in self?.uploadGIF() },
            .separator,
            .header(String(localized: "保存")),
            .item(title: String(localized: "MP4 で保存…"), image: symbol("square.and.arrow.down")) { [weak self] in self?.saveMovie() },
            gifProgress != nil
                ? .disabled(title: String(localized: "GIF で保存…（作成中…）"))
                : isMakingGIF
                    ? .disabled(title: String(localized: "GIF で保存…"))
                    : .item(title: String(localized: "GIF で保存…"), image: symbol("photo.on.rectangle")) { [weak self] in self?.saveGIF() },
            .item(title: String(localized: "Finder で表示"), image: symbol("folder")) { [weak self] in self?.revealInFinder() },
            .separator,
            .item(title: String(localized: "履歴…"), image: symbol("clock.arrow.circlepath")) { [weak self] in self?.openHistory() },
            .separator,
            .item(title: String(localized: "閉じる"), image: symbol("xmark")) { [weak self] in self?.close() },
        ] + AccessibilityPermission.menuCaptureHint)
    }

    /// 短い知らせを出す（sticky なら、次の知らせを出すまで消さない。上げている途中など）
    private func show(_ text: String, sticky: Bool = false) {
        notice = text
        noticeTask?.cancel()
        guard !sticky else { return }
        noticeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            self?.notice = nil
        }
    }

    private func clearNotice() {
        noticeTask?.cancel()
        noticeTask = nil
        notice = nil
    }
}
