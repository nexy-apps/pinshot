import AppKit
import SwiftUI

/// 設定のウィンドウ。macOS の設定画面と同じく、上のタブで項目を分ける
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    static let shared = SettingsWindowController()

    private var window: NSWindow?
    private var tabs: NSTabViewController?
    private var loginItem: LoginItemModel?
    private var shortcutRecorder: ShortcutRecorderModel?

    /// 設定のタブ（ほかの場所から、決まったタブを開くときに使う。タブの名前は訳すので、名前ではなくこれで選ぶ）
    enum Tab: String {
        case general
        case pin
        case export
        case history
        case share
        case shortcuts
    }

    /// 設定のウィンドウを出す。tab を渡すと、そのタブを開く
    func show(tab: Tab? = nil) {
        // 窓を出している間だけ、許可の状態を確かめ直す（閉じたら windowWillClose でやめる）
        if window?.isVisible != true { PermissionModel.shared.startWatching() }
        if window == nil {
            let settings = AppSettings.shared
            let tabs = SettingsTabViewController()
            tabs.tabStyle = .toolbar
            let loginItem = LoginItemModel()
            tabs.addTabViewItem(makeTab(.general, String(localized: "一般"), symbol: "gearshape", view: GeneralSettingsView(
                settings: settings,
                loginItem: loginItem,
                permission: .shared,
                updates: .shared
            )))
            tabs.addTabViewItem(makeTab(.pin, String(localized: "画像"), symbol: "photo.on.rectangle", view: PinSettingsView(settings: settings)))
            tabs.addTabViewItem(makeTab(.export, String(localized: "保存"), symbol: "square.and.arrow.down", view: ExportSettingsView(settings: settings)))
            tabs.addTabViewItem(makeTab(.history, String(localized: "履歴"), symbol: "clock.arrow.circlepath", view: HistorySettingsView(settings: settings)))
            tabs.addTabViewItem(makeTab(.share, String(localized: "共有"), symbol: "link", view: ShareSettingsView(settings: settings)))
            let recorder = ShortcutRecorderModel(settings: settings)
            tabs.addTabViewItem(makeTab(.shortcuts, String(localized: "ショートカット"), symbol: "keyboard", view: ShortcutSettingsView(
                settings: settings,
                recorder: recorder
            )))

            let window = NSWindow(contentViewController: tabs)
            window.styleMask = [.titled, .closable]
            // 最初のタブの名前を、ウィンドウの名前にする（何もしないと「Untitled」になる）
            window.title = tabs.tabViewItems.first?.label ?? String(localized: "設定")
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            recorder.window = window
            self.window = window
            self.tabs = tabs
            self.loginItem = loginItem
            shortcutRecorder = recorder
        }
        loginItem?.refresh()
        AppUpdates.shared.refresh()
        if let tab, let tabs, let index = tabs.tabViewItems.firstIndex(where: { ($0.identifier as? String) == tab.rawValue }) {
            tabs.selectedTabViewItemIndex = index
        }
        if let window { DockIcon.present(window) }
    }

    private func makeTab<Content: View>(_ tab: Tab, _ label: String, symbol: String, view: Content) -> NSTabViewItem {
        let controller = NSHostingController(rootView: view)
        controller.title = label
        // タブごとの中身の大きさに合わせて、ウィンドウの大きさを変える
        controller.sizingOptions = [.preferredContentSize]
        let item = NSTabViewItem(viewController: controller)
        item.identifier = tab.rawValue
        item.label = label
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        return item
    }

    func windowWillClose(_ notification: Notification) {
        // 記録の途中で閉じたら、記録をやめる（キーの横取りも止める）
        shortcutRecorder?.stop()
        PermissionModel.shared.stopWatching()
    }

    func windowDidResignKey(_ notification: Notification) {
        // ほかのウィンドウ・アプリに移ったら、記録をやめる
        shortcutRecorder?.stop()
    }
}

/// 設定のタブ。選んだタブの名前を、ウィンドウの名前にする（macOS の設定画面と同じ）
private final class SettingsTabViewController: NSTabViewController {
    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        if let label = tabViewItem?.label {
            view.window?.title = label
        }
    }
}
