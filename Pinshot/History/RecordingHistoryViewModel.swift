import AppKit
import Combine

/// 録画の一覧（履歴のウィンドウの「録画」）の選択と操作。
/// 選び方は、ほかの一覧と同じ（クリック・⌘ + クリック・shift + クリック・⌘A・矢印キー）。
/// 録画からいつでも同じ GIF を作り直せるので、GIF はアプリの中に残さない。上げた GIF は、上げたものの履歴が覚えている
/// 元の録画の名前（sourceName）で結び付けて、印とリンクを出す
@MainActor
final class RecordingHistoryViewModel: ObservableObject, HistoryListModel {
    let store: RecordingStore
    @Published private(set) var selection = ListSelection()
    /// マウスを乗せている 1 本
    @Published var hovered: UUID?
    /// GIF を作って保存している録画（作っている間は、同じ録画でもう一度押せない）
    @Published private(set) var exporting: Set<UUID> = []
    /// 読み込んだ縮小画像と長さ（1 本につき 1 回読む。削除された録画の分は掃除する）
    @Published private var thumbnails: [UUID: NSImage] = [:]
    @Published private var durations: [UUID: TimeInterval] = [:]
    private var loading: Set<UUID> = []
    private var entriesObserver: AnyCancellable?
    let notice: HistoryNotice

    init(store: RecordingStore, notice: HistoryNotice) {
        self.store = store
        self.notice = notice
        entriesObserver = store.$entries.sink { [weak self] entries in
            self?.pruneCachedMetadata(keeping: Set(entries.map(\.id)))
        }
    }

    /// 一覧から外れた録画の縮小画像・長さを手放す
    private func pruneCachedMetadata(keeping ids: Set<UUID>) {
        thumbnails = thumbnails.filter { ids.contains($0.key) }
        durations = durations.filter { ids.contains($0.key) }
    }

    var listedEntries: [RecordingHistoryEntry] { store.entries }

    func updateSelection(_ change: (inout ListSelection) -> Void) {
        change(&selection)
    }

    /// url の録画だけを選ぶ（録画の窓の「履歴」から開いたとき）
    func reveal(url: URL) {
        guard let entry = store.entry(for: url) else { return }
        selectOnly(entry.id)
    }

    // MARK: - 縮小画像と長さ

    func thumbnail(for entry: RecordingHistoryEntry) -> NSImage? { thumbnails[entry.id] }

    /// 長さ（例: 「0:12」。読む前は nil）
    func durationText(for entry: RecordingHistoryEntry) -> String? {
        durations[entry.id].map(RecordingRules.elapsedText)
    }

    /// 縮小画像と長さを読む（まだなら。一覧に出たときに呼ぶ）
    func load(_ entry: RecordingHistoryEntry) {
        guard thumbnails[entry.id] == nil, !loading.contains(entry.id) else { return }
        loading.insert(entry.id)
        Task {
            async let frame = GIFExporter.firstFrame(of: entry.url, maxSide: 480)
            async let info = RecordingActions.info(of: entry.url)
            let (image, details) = await (frame, info)
            loading.remove(entry.id)
            guard store.entries.contains(where: { $0.id == entry.id }) else { return }
            if let image { thumbnails[entry.id] = NSImage(cgImage: image, size: .zero) }
            if let details { durations[entry.id] = details.duration }
        }
    }

    // MARK: - 上げた GIF

    /// この録画を GIF にして上げた、いちばん新しいもの（どの上げる先でも。なければ nil）
    func upload(for entry: RecordingHistoryEntry) -> UploadHistoryEntry? {
        UploadHistory.shared.latestEntry(forSource: entry.name)
    }

    /// いまの上げる先に、もう上げているか（上げていれば「リンク」は、作り直さずに前のリンクをコピーする）
    func hasUploadedToCurrentDestination(_ entry: RecordingHistoryEntry) -> Bool {
        UploadHistory.shared.latestEntryForCurrentDestination(forSource: entry.name) != nil
    }

    // MARK: - 操作

    /// 浮かせて再生する（たくさん開きすぎないよう、5 本まで。もう浮かせていれば、前に出す）
    func play(_ entries: [RecordingHistoryEntry]) {
        let targets = Array(entries.prefix(5))
        guard !targets.isEmpty else { return }
        Task {
            var alreadyOpen = 0
            for entry in targets {
                if await !RecordingActions.play(entry.url) { alreadyOpen += 1 }
            }
            if alreadyOpen == targets.count { notice.show(String(localized: "すでに浮かせています")) }
        }
    }

    /// 動画（MP4）を、ファイルとしてクリップボードに入れる（Finder・チャットなどに貼り付けられる）
    func copyFiles(_ entries: [RecordingHistoryEntry]) {
        guard !entries.isEmpty else { return }
        RecordingActions.copyFiles(entries.map(\.url))
        notice.show(entries.count == 1 ? String(localized: "動画（MP4）をコピーしました") : String(localized: "\(entries.count) 本の動画（MP4）をコピーしました"))
    }

    /// GIF を作って、クリップボードに入れる（1 本ずつ。同じ録画の GIF は作り直さない）
    func copyGIF(_ entries: [RecordingHistoryEntry]) {
        guard let entry = startMakingGIF(entries, action: String(localized: "GIF をコピー")) else { return }
        RecordingActions.copyGIF(
            entry.url,
            progress: gifProgress,
            done: { [weak self] copied in
                self?.finishMakingGIF(entry, message: copied ? String(localized: "GIF をコピーしました") : String(localized: "GIF をコピーできませんでした"))
            }
        )
    }

    /// GIF にして上げ、共有リンクをコピーする（上げてあれば、作り直さずに前のリンク。1 本ずつ）
    func copyLink(_ entries: [RecordingHistoryEntry]) {
        guard let entry = oneOf(entries, action: String(localized: "共有リンクをコピー")) else { return }
        UploadCenter.shared.shareGIF(fromMovieAt: entry.url) { [weak self] status in
            self?.notice.show(status.displayText, working: status.isWorking)
        }
    }

    /// MP4 で保存する（1 本ずつ）
    func saveMovie(_ entries: [RecordingHistoryEntry]) {
        guard let entry = oneOf(entries, action: String(localized: "MP4 で保存")) else { return }
        RecordingActions.saveMovie(entry.url) { [weak self] in self?.notice.show(String(localized: "保存しました")) }
    }

    /// GIF を作って保存する（1 本ずつ。作っている間は、下に進み具合を出す）
    func saveGIF(_ entries: [RecordingHistoryEntry]) {
        guard let entry = startMakingGIF(entries, action: String(localized: "GIF で保存")) else { return }
        RecordingActions.saveGIF(
            entry.url,
            progress: gifProgress,
            finished: { [weak self] succeeded in
                guard let self else { return }
                if succeeded {
                    if AppSettings.shared.saveMode == .ask {
                        self.finishMakingGIF(entry, message: String(localized: "GIF を作りました（保存先を選んでください）"))
                    } else {
                        self.exporting.remove(entry.id)
                    }
                } else {
                    self.exporting.remove(entry.id)
                    self.notice.clear()
                }
            },
            onSaved: { [weak self] in self?.notice.show(String(localized: "GIF を保存しました")) }
        )
    }

    // MARK: - GIF を作っている間（コピー・保存で同じ）

    /// 1 本だけ選んでいて、その録画の GIF をまだ作っていなければ、作り始めの印と知らせを出して、その 1 本を返す
    private func startMakingGIF(_ entries: [RecordingHistoryEntry], action: String) -> RecordingHistoryEntry? {
        guard let entry = oneOf(entries, action: action), !exporting.contains(entry.id) else { return nil }
        exporting.insert(entry.id)
        notice.show(RecordingRules.gifMakingText(), working: true)
        return entry
    }

    /// 作っている進み具合を、下の知らせに出す
    private var gifProgress: @MainActor @Sendable (Double) -> Void {
        { [weak self] value in self?.notice.show(RecordingRules.gifMakingText(progress: value), working: true) }
    }

    private func finishMakingGIF(_ entry: RecordingHistoryEntry, message: String) {
        exporting.remove(entry.id)
        notice.show(message)
    }

    func revealInFinder(_ entries: [RecordingHistoryEntry]) {
        guard !entries.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting(entries.map(\.url))
    }

    /// 削除する（確かめてから。浮かせている録画の窓も閉じる。保存した MP4・GIF・上げた GIF は消えない）
    func remove(_ entries: [RecordingHistoryEntry]) {
        guard !entries.isEmpty else { return }
        // 数で語順が変わる言語があるので、文ごと訳す
        let message = entries.count == 1
            ? String(localized: "この録画を削除しますか？")
            : String(localized: "選んだ \(entries.count) 本の録画を削除しますか？")
        AppAlert.confirm(
            message,
            detail: String(localized: "元に戻せません。浮かせている録画は閉じます（保存した MP4・GIF と、アップロードした GIF は削除されません）。"),
            confirmTitle: entries.count == 1 ? String(localized: "削除") : String(localized: "\(entries.count) 本を削除"),
            in: CaptureHistoryWindowController.shared.window
        ) { [weak self] in
            guard let self else { return }
            self.selection.remove(Set(entries.map(\.id)))
            self.store.remove(entries)
            self.notice.show(entries.count == 1 ? String(localized: "録画を削除しました") : String(localized: "\(entries.count) 本の録画を削除しました"))
        }
    }

    /// 1 本ずつの操作で、2 本以上を選んでいるときは知らせて nil（1 本なら、その 1 本）
    private func oneOf(_ entries: [RecordingHistoryEntry], action: String) -> RecordingHistoryEntry? {
        guard entries.count <= 1 else {
            notice.show(String(localized: "「\(action)」は 1 本ずつ選択してください"))
            return nil
        }
        return entries.first
    }

    // MARK: - キー

    /// 一覧のキー操作。扱ったら true（リストのときだけ ↑ ↓ でも動かす。return は浮かせて再生、⌘C は MP4 をコピー）
    func handleKey(_ event: NSEvent) -> Bool {
        handleListKey(
            event,
            horizontal: true,
            vertical: AppSettings.shared.recordingHistoryLayout == .list,
            remove: { self.remove($0) },
            activate: { self.play($0) },
            copy: { self.copyFiles($0) }
        )
    }
}
