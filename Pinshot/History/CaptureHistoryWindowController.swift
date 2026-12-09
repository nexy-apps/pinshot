import AppKit
import SwiftUI

/// 履歴のウィンドウ（撮った画像・読み取った文字・録画・上げたものの一覧）
@MainActor
final class CaptureHistoryWindowController: NSObject, NSWindowDelegate {
    static let shared = CaptureHistoryWindowController()

    private(set) var window: NSWindow?
    private let state = HistoryWindowState()
    private let notice = HistoryNotice()
    private lazy var imageModel = CaptureHistoryViewModel(history: .shared, notice: notice)
    private lazy var textModel = TextHistoryViewModel(history: .shared, notice: notice)
    private lazy var recordingModel = RecordingHistoryViewModel(store: .shared, notice: notice)
    private lazy var uploadModel = UploadHistoryViewModel(history: .shared, notice: notice)
    private var keyMonitor: Any?

    /// ウィンドウの大きさ。下の帯のボタン（録画の一覧がいちばん多い）が「…」で切れずに読めるよう、幅は広めにする
    static let defaultSize = NSSize(width: 1040, height: 600)
    static let minimumSize = NSSize(width: 960, height: 380)

    /// ウィンドウを開いて、tab の一覧を見せる（selecting を渡すと、文字の一覧でその 1 件を、
    /// selectingRecording を渡すと、録画の一覧でその録画を選ぶ）
    func show(tab: HistoryTab = .images, selecting id: UUID? = nil, selectingRecording recording: URL? = nil) {
        // どこから開いても（ツールバー・右クリック・メニューバー・ショートカット・吹き出しなど）、編集中の画像は編集を終える
        PinManager.shared.endEditing()
        state.tab = tab
        // 録画は一覧のファイルを持たないので、開くたびにフォルダの中身を数え直す（Finder で消したものも外れる）。
        // 期間切れの整理も選択処理の前に済ませる
        RecordingStore.shared.refresh()
        CaptureHistory.shared.pruneExpired()
        TextHistory.shared.pruneExpired()
        if tab == .texts, let id { textModel.reveal(id) }
        if tab == .recordings, let recording { recordingModel.reveal(url: recording) }
        if window == nil {
            let view = HistoryWindowView(
                state: state, notice: notice, imageModel: imageModel, textModel: textModel,
                recordingModel: recordingModel, uploadModel: uploadModel
            )
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = String(localized: "履歴")
            window.styleMask = [.titled, .closable, .resizable, .miniaturizable]
            window.setContentSize(Self.defaultSize)
            window.contentMinSize = Self.minimumSize
            window.isReleasedWhenClosed = false
            window.setFrameAutosaveName("CaptureHistoryWindow")
            window.delegate = self
            if window.frame.origin == .zero { window.center() }
            self.window = window
        }
        if let window { widenIfNeeded(window) }
        startKeyMonitor()
        if let window { DockIcon.present(window) }
    }

    /// 前に開いたときの大きさ（覚えている大きさ）が、いまの最小より狭ければ、決まった幅に広げる（画面からはみ出さないように）
    private func widenIfNeeded(_ window: NSWindow) {
        let content = window.contentRect(forFrameRect: window.frame)
        guard content.width < Self.minimumSize.width || content.height < Self.minimumSize.height else { return }
        let size = NSSize(width: max(content.width, Self.defaultSize.width), height: max(content.height, Self.minimumSize.height))
        window.setContentSize(size)
        if let visible = (window.screen ?? NSScreen.main)?.visibleFrame, !visible.contains(window.frame) {
            window.center()
        }
    }

    func windowWillClose(_ notification: Notification) {
        stopKeyMonitor()
        imageModel.clearSelection()
        textModel.clearSelection()
        recordingModel.clearSelection()
        uploadModel.clearSelection()
        textModel.discardDrafts()
    }

    /// 一覧のキー操作（delete・return・⌘C・⌘A・esc・矢印。一覧のウィンドウが前にあるときだけ）。
    /// 探す欄に打っている間は、欄に任せる
    private func startKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let window = self.window, event.window === window,
                  !(window.firstResponder is NSText) else { return event }
            let handled = switch self.state.tab {
            case .images: self.imageModel.handleKey(event)
            case .texts: self.textModel.handleKey(event)
            case .recordings: self.recordingModel.handleKey(event)
            case .uploads: self.uploadModel.handleKey(event)
            }
            return handled ? nil : event
        }
    }

    private func stopKeyMonitor() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
    }
}
