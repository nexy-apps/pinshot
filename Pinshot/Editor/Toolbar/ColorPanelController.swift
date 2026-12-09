import AppKit

// MARK: - 色のパネル

/// macOS のカラーパネルで、オリジナルの色を選ぶ
@MainActor
final class ColorPanelController: NSObject {
    static let shared = ColorPanelController()

    private weak var state: EditorState?
    /// このパネルを開いてから、最近使った色にもう入れたか（2 回目からは先頭を差し替える）
    private var addedInThisSession = false
    /// パネルへ色を書き戻している最中（値代入時の不要な変更通知を防ぐ）
    private var isUpdatingPanel = false
    private weak var previousKeyWindow: NSWindow?
    private var closeObserver: Any?

    func open(for state: EditorState) {
        self.state = state
        addedInThisSession = false
        let panel = NSColorPanel.shared
        // カラーパネル自身が開いたまま再オープンされても、元の画像ウィンドウへの復帰先を失わない
        if let key = NSApp.keyWindow, key !== panel {
            previousKeyWindow = key
        }
        if closeObserver == nil {
            // 閉じたら、ほかのアプリより前に残らないよう階層を戻し、画像のウィンドウにキー操作を戻す
            closeObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification,
                object: NSColorPanel.shared,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    NSColorPanel.shared.level = .normal
                    self?.previousKeyWindow?.makeKey()
                }
            }
        }
        panel.showsAlpha = false
        panel.isContinuous = true
        isUpdatingPanel = true
        panel.color = state.color.nsColor
        isUpdatingPanel = false
        panel.setTarget(self)
        panel.setAction(#selector(colorDidChange(_:)))
        // 浮かせた画像やツールバーより前に出す
        panel.level = .popUpMenu
        NSApp.activate()
        panel.orderFrontRegardless()
        panel.makeKey()
    }

    @objc private func colorDidChange(_ sender: NSColorPanel) {
        guard !isUpdatingPanel, let state, let color = RGBAColor(nsColor: sender.color) else { return }
        state.color = color
        state.rememberCustomColor(color, replacingFirst: addedInThisSession)
        if !RGBAColor.palette.contains(color) {
            addedInThisSession = true
        }
    }
}
