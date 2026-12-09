import AppKit

/// いま開いているメニュー（ツールバーの ▾・右クリック・メニューバーなど）を覚えておき、閉じられるようにする。
/// メニューを開いている間は、macOS がメニューの操作だけを受け付けるので、ショートカットで撮り始めても範囲を選べない。
/// そのため、撮るときは画面を撮ったあとで（開いたメニューも写るように）、ほかの操作は先に、開いているメニューを閉じる
@MainActor
enum OpenMenus {
    private static var menus: [NSMenu] = []
    private static var observer: Observer?

    @MainActor
    private final class Observer: NSObject {
        @objc func didBegin(_ note: Notification) {
            guard let menu = note.object as? NSMenu else { return }
            OpenMenus.menus.append(menu)
        }

        @objc func didEnd(_ note: Notification) {
            guard let menu = note.object as? NSMenu else { return }
            OpenMenus.menus.removeAll { $0 === menu }
        }
    }

    /// メニューが開いた・閉じたのを見始める（起動したときに一度だけ）
    static func startObserving() {
        guard observer == nil else { return }
        let target = Observer()
        observer = target
        let center = NotificationCenter.default
        center.addObserver(target, selector: #selector(Observer.didBegin(_:)), name: NSMenu.didBeginTrackingNotification, object: nil)
        center.addObserver(target, selector: #selector(Observer.didEnd(_:)), name: NSMenu.didEndTrackingNotification, object: nil)
    }

    /// 開いているメニューがあるか
    static var isAnyOpen: Bool { !menus.isEmpty }

    /// 開いているメニューをすべて閉じる
    static func closeAll() {
        for menu in menus.reversed() {
            menu.cancelTrackingWithoutAnimation()
        }
    }
}
