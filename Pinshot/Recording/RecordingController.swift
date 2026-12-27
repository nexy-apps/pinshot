import AppKit
import ScreenCaptureKit
import SwiftUI

/// 画面の録画を始める・止める入口（同時に 1 つだけ）。
/// 録画中は、範囲の外側に赤い点線の枠と、近くに操作パネル（経過時間・停止・やめる）を出す（どちらも録画には写さない）。
/// 止めたら、録画を浮かせて再生する（RecordingPlayer）
@MainActor
final class RecordingController {
    static let shared = RecordingController()

    /// 録画を始めた・止めたとき（メニューバーのアイコンを変える）
    var onStateChange: ((Bool) -> Void)?

    private var recorder: ScreenRecorder?
    private var screen: NSScreen?
    private var rect: NSRect = .zero
    private var border: NSWindow?
    private var panel: NSPanel?
    /// カーソルを強調する窓（設定がオフのときは nil）
    private var highlight: CursorHighlightOverlay?
    private let model = RecordingPanelModel()
    private var startedAt: Date?
    private var ticker: Timer?
    /// 始めてから止めるまで（準備の間も含む）
    private var isActive = false {
        didSet { if isActive != oldValue { onStateChange?(isActive) } }
    }
    private var isStopping = false
    /// 録画開始の非同期処理と世代番号（停止・やり直し後に古いタスクが再開しないように）
    private var sessionID: UInt64 = 0
    private var startTask: Task<Void, Never>?

    var isRecording: Bool { isActive }

    /// 録画に写る範囲（赤い点線の枠を含む）。操作パネルの説明の吹き出しは、ここに重ねない
    /// （枠と操作パネルは録画から除いているが、吹き出しは録画の途中で新しく出る窓なので、重なると写ってしまう）
    var hintKeepOutRect: NSRect? {
        guard isActive else { return nil }
        return border?.frame ?? rect
    }

    /// rect（スクリーン座標）の録画を始める。画面をまたぐときは、screen の中だけにする
    func start(screen: NSScreen, rect: NSRect) {
        guard !isActive else { return }
        let rect = rect.intersection(screen.frame).integral
        guard rect.width >= 8, rect.height >= 8 else { return }
        isActive = true
        isStopping = false
        sessionID &+= 1
        let currentSession = sessionID
        self.screen = screen
        self.rect = rect
        model.elapsed = 0
        model.isReady = false
        model.audio = AppSettings.shared.recordingAudio
        // 録画の途中で設定を変えても、この録画の見た目は変えない
        let highlightStyle = AppSettings.shared.cursorHighlightStyle
        model.stop = { [weak self] in self?.stop() }
        model.cancel = { [weak self] in self?.cancel() }
        showBorder()
        showPanel()

        startTask?.cancel()
        startTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                // マイクを使うときは、許可を確かめる（使えなければ、マイクなしで録るか聞く）
                guard let audio = await self.resolveAudio(self.model.audio) else {
                    if self.sessionID == currentSession { self.cancel() }
                    return
                }
                guard self.sessionID == currentSession, self.isActive, !self.isStopping else { return }
                self.model.audio = audio
                // 枠と操作パネルは写さない（浮かせた画像などは写す）。どちらも出したばかりなので、画面に出ていない窓も入れた一覧から探す
                let content = try await ScreenCapturer.shareableContent(onScreenOnly: false)
                guard self.sessionID == currentSession, self.isActive, !self.isStopping else { return }
                guard let display = content.display(for: screen) else { throw ScreenRecorder.RecorderError.cannotWrite }
                let mine = Set([self.border, self.panel].compactMap { $0.map { CGWindowID($0.windowNumber) } })
                let filter = ScreenCapturer.displayFilter(display, content: content, excluding: mine)
                let size = RecordingRules.pixelSize(points: rect.size, scale: screen.backingScaleFactor)
                let recorder = try ScreenRecorder(
                    filter: filter,
                    sourceRect: RecordingRules.localRect(rect, inScreenFrame: screen.frame),
                    pixelWidth: size.width,
                    pixelHeight: size.height,
                    audio: audio,
                    url: try RecordingStore.shared.newURL()
                )
                // 録画は 1 つだけ（shared）なので、止まった知らせはそのまま返す
                recorder.onError = { error in
                    Task { @MainActor in RecordingController.shared.fail(error) }
                }
                // 準備している間に止めた・やめたとき
                guard self.sessionID == currentSession, self.isActive, !self.isStopping else { return }
                self.recorder = recorder
                // 最初のコマから写るように、録画を始める直前に出す
                self.highlight = highlightStyle.map { CursorHighlightOverlay(rect: rect, style: $0, panel: self.panel) }
                try await recorder.start()
                // start() 待機中に止められた場合は直ちに片付け、タイマーを動かさない
                guard self.sessionID == currentSession, self.isActive, !self.isStopping else {
                    await recorder.cancel()
                    return
                }
                self.startedAt = Date()
                self.model.isReady = true
                self.startTicker()
            } catch {
                guard self.sessionID == currentSession else { return }
                self.fail(error)
            }
        }
    }

    /// audio で録れるか確かめる。マイクを使うのに、マイクがない・許可がないときは、マイクなしで録るか聞く（やめたら nil）
    private func resolveAudio(_ audio: RecordingAudio) async -> RecordingAudio? {
        guard audio.capturesMicrophone else { return audio }
        let problem: (message: String, detail: String)
        if !MicrophoneCapture.isAvailable {
            problem = (String(localized: "マイクが見つかりませんでした"), String(localized: "マイクの音声を含めるには、マイクを接続してから録画し直してください。"))
        } else if await MicrophonePermission.requestIfNeeded() {
            return audio
        } else {
            problem = (String(localized: "マイクを使う許可がありません"), String(localized: "マイクの音声を含めるには、システム設定の「プライバシーとセキュリティ」→「マイク」で Pinshot をオンにしてください。"))
        }
        // 聞いている間に止めた・やめたとき
        guard isActive, !isStopping else { return nil }
        let without = audio.withoutMicrophone
        var choices = [without == .none ? String(localized: "音なしで録画する") : String(localized: "\(String(localized: without.label))だけで録画する")]
        if MicrophoneCapture.isAvailable { choices.append(String(localized: "システム設定を開く")) }
        return await withCheckedContinuation { continuation in
            AppAlert.choose(problem.message, detail: problem.detail, choices: choices, onCancel: {
                continuation.resume(returning: nil)
            }) { index in
                if index != 0 { MicrophonePermission.openSettings() }
                continuation.resume(returning: index == 0 ? without : nil)
            }
        }
    }

    /// 止めて、録画を浮かせる
    func stop() {
        guard isActive, !isStopping else { return }
        isStopping = true
        guard let recorder else {
            // まだ録画が始まっていない
            finish()
            return
        }
        let rect = rect
        let screen = screen
        // カーソルの円は、取り込みが止まるまで出しておく（先に消すと、録画の終わりだけ円が消える）。
        // finish() で消さないように、ここで受け取っておく（すぐ次の録画を始めても、消すのはこの録画の円だけ）
        let highlight = highlight
        self.highlight = nil
        highlight?.endRipples()
        finish()
        Task { @MainActor in
            do {
                let url = try await recorder.stop { highlight?.close() }
                RecordingStore.shared.didAdd()
                RecordingPlayer.show(url: url, pointSize: rect.size, around: rect, on: screen, copiesToClipboard: AppSettings.shared.copyAfterCapture)
            } catch {
                AppAlert.inform(String(localized: "録画を保存できませんでした"), detail: error.localizedDescription)
            }
        }
    }

    /// 止めて、録画を捨てる
    func cancel() {
        guard isActive else { return }
        isStopping = true
        let recorder = recorder
        finish()
        Task { await recorder?.cancel() }
    }

    private func fail(_ error: Error) {
        // 止めたあとに届いた知らせは、気にしない
        guard isActive else { return }
        let recorder = recorder
        finish()
        Task { await recorder?.cancel() }
        if ScreenPermission.isPermissionError(error) {
            WelcomeWindowController.shared.show()
        } else {
            AppAlert.inform(String(localized: "録画できませんでした"), detail: error.localizedDescription)
        }
    }

    /// 枠・操作パネル・カーソルの円を片付けて、録画していない状態に戻す
    private func finish() {
        sessionID &+= 1
        startTask?.cancel()
        startTask = nil
        ticker?.invalidate()
        ticker = nil
        border?.orderOut(nil)
        border = nil
        panel?.orderOut(nil)
        panel = nil
        highlight?.close()
        highlight = nil
        recorder = nil
        startedAt = nil
        isActive = false
    }

    /// 経過時間を出し、上限に来たら止める
    private func startTicker() {
        ticker = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let startedAt = self.startedAt else { return }
                let elapsed = Date().timeIntervalSince(startedAt)
                self.model.elapsed = elapsed
                if elapsed >= RecordingRules.maxDuration { self.stop() }
            }
        }
    }

    // MARK: - 枠と操作パネル

    /// 録画している範囲を、外側の赤い点線で示す（範囲の内側には描かないので写らない）
    private func showBorder() {
        border = CaptureOutline.show(around: rect)
    }

    /// 操作パネルを、枠の下 → 上 → 枠の中の下の順に、画面に収まる場所へ置く（ドラッグで動かせる）
    private func showPanel() {
        guard let screen else { return }
        let hosting = FirstMouseHostingView(rootView: RecordingPanelView(model: model))
        let size = hosting.fittingSize
        let visible = screen.visibleFrame
        let gap: CGFloat = 12
        let candidates = [
            NSPoint(x: rect.midX - size.width / 2, y: rect.minY - gap - size.height),
            NSPoint(x: rect.midX - size.width / 2, y: rect.maxY + gap),
            NSPoint(x: rect.midX - size.width / 2, y: rect.minY + gap),
        ]
        let origin = ScreenGeometry.firstFittingOrigin(candidates, size: size, in: visible)

        let panel = OverlayPanel(contentRect: NSRect(origin: origin, size: size), level: .statusBar)
        panel.isMovableByWindowBackground = true
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.autoresizingMask = [.width, .height]
        panel.contentView = hosting
        panel.orderFrontRegardless()
        self.panel = panel
    }
}

/// 録画中の操作パネルの状態
@MainActor
final class RecordingPanelModel: ObservableObject {
    @Published var elapsed: TimeInterval = 0
    /// 録画が始まったか（準備している間は「準備しています…」）
    @Published var isReady = false
    /// 入れている音（音なしのときは、印を出さない）
    @Published var audio: RecordingAudio = .none
    var stop: () -> Void = {}
    var cancel: () -> Void = {}
}

/// 録画中の操作パネルの中身（● 経過時間・停止・やめる。README の画像を作るプログラムも使う）
struct RecordingPanelView: View {
    @ObservedObject var model: RecordingPanelModel

    private var remaining: TimeInterval { RecordingRules.maxDuration - model.elapsed }

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(Color.red)
                .frame(width: 10, height: 10)
                .opacity(model.isReady ? 1 : 0.4)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.isReady ? RecordingRules.elapsedText(model.elapsed) : String(localized: "準備しています…"))
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                // 上限の 1 分前から、残りの時間を出す
                if model.isReady, remaining <= 60 {
                    Text("あと \(RecordingRules.elapsedText(remaining)) で止まります")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                }
            }
            .frame(minWidth: 64, alignment: .leading)
            // 音を録っているときは、何の音かの印を出す
            if model.audio != .none {
                Image(systemName: model.audio.symbolName)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .hoverHint("録画の音：\(model.audio.label)", keepOut: { RecordingController.shared.hintKeepOutRect })
            }
            Button(action: model.stop) {
                Label("停止", systemImage: "stop.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .frame(height: 24)
                    .background(Capsule().fill(Color.red))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .hoverHint("録画を停止して浮かせて再生する（メニューバーやショートカットでも停止可能）", keepOut: { RecordingController.shared.hintKeepOutRect })
            .hoverRole()
            Button("破棄", action: model.cancel)
                .controlSize(.small)
                .hoverHint("録画を停止して破棄する", keepOut: { RecordingController.shared.hintKeepOutRect })
                .hoverRole()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.15)))
        .fixedSize()
    }
}
