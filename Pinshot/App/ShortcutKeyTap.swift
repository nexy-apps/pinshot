import AppKit

/// メニューを開いている間（Pinshot のメニュー・ほかのアプリのメニューバーのメニュー）も、ショートカットを効かせる。
///
/// Carbon のショートカット（HotKey）は、どこかでメニューを開いている間は macOS から届かないことがある。
/// アクセシビリティを許可しているときだけ、キーの入力を横で見て、割り当てたショートカットと同じなら知らせる。
/// 見るのは「ショートカットかどうか」だけで、キーを記録・送信はしない。キーはそのまま元の行き先へ渡す
@MainActor
final class ShortcutKeyTap {
    /// 押されたショートカットを知らせる
    var onShortcut: ((ShortcutAction) -> Void)?
    /// 割り当てたショートカット（AppDelegate が登録し直すたびに入れ替える）
    var shortcuts: [ShortcutAction: Shortcut] = [:]

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    /// 許可されたあとにアプリへ戻ったときに再試行するための監視
    private var activationObserver: NSObjectProtocol?

    /// アクセシビリティを許可していれば、キーを見始める。まだならアプリがアクティブになったときに試す
    func start() {
        guard tap == nil else { return }
        if install() {
            removeActivationObserver()
            return
        }
        observeActivationIfNeeded()
    }

    func stop() {
        removeActivationObserver()
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
            self.tap = nil
        }
        if let source {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            self.source = nil
        }
    }

    private func observeActivationIfNeeded() {
        guard activationObserver == nil else { return }
        activationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.start()
            }
        }
    }

    private func removeActivationObserver() {
        if let activationObserver {
            NotificationCenter.default.removeObserver(activationObserver)
            self.activationObserver = nil
        }
    }

    private func install() -> Bool {
        guard AccessibilityPermission.isGranted else { return false }
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, userInfo in
                if let userInfo {
                    let keyTap = Unmanaged<ShortcutKeyTap>.fromOpaque(userInfo).takeUnretainedValue()
                    keyTap.received(type: type, event: event)
                }
                // キーは変えずに、そのまま渡す
                return Unmanaged.passUnretained(event)
            },
            userInfo: userInfo
        ) else { return false }
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        // メニューを開いている間（イベントを追っているモード）も動くよう、共通のモードに入れる
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        self.source = source
        return true
    }

    /// キーが押された（メインスレッドで呼ばれる）
    nonisolated private func received(type: CGEventType, event: CGEvent) {
        // 長く止まると macOS が止めるので、また動かす（属性を読む前に種別だけ先に見る）
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            MainActor.assumeIsolated {
                if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            }
            return
        }
        guard type == .keyDown else { return }
        let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        guard !isRepeat else { return }
        // CGEvent の修飾キーは、AppKit の修飾キーと同じ値
        let modifiers = Shortcut.carbonModifiers(from: NSEvent.ModifierFlags(rawValue: UInt(event.flags.rawValue)))
        guard modifiers != 0 else { return }
        let keyCode = UInt32(event.getIntegerValueField(.keyboardEventKeycode))
        MainActor.assumeIsolated {
            guard let action = shortcuts.first(where: { $0.value.keyCode == keyCode && $0.value.modifiers == modifiers })?.key else { return }
            onShortcut?(action)
        }
    }
}
