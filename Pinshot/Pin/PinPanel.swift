import AppKit

/// 撮った画像を浮かせる、枠のない最前面のウィンドウ
final class PinPanel: OverlayPanel {
    init(contentRect: NSRect) {
        super.init(contentRect: contentRect)
        isMovableByWindowBackground = false
        becomesKeyOnlyIfNeeded = false
        animationBehavior = .none
    }

    // 枠のないウィンドウは、既定ではキー入力を受けられないので許可する
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// 画像を押したら、その画像を前に出す（重なりの順番は、マウスを乗せたときやキーになったときではなく、押したときだけ変える）
    override func sendEvent(_ event: NSEvent) {
        if Self.pressEvents.contains(event.type) {
            orderFrontRegardless()
        }
        super.sendEvent(event)
    }

    /// 前に出すきっかけにする、押す操作
    static let pressEvents: Set<NSEvent.EventType> = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
}

/// 画像の外に出す部品（閉じるボタン・操作バーなど）を載せるウィンドウ。画像のウィンドウの子ウィンドウにする
final class PinAccessoryPanel: OverlayPanel {
    /// 部品を押したら、親の画像のウィンドウごと前に出す（画像を押したときと同じ）
    override func sendEvent(_ event: NSEvent) {
        if PinPanel.pressEvents.contains(event.type) {
            parent?.orderFrontRegardless()
        }
        super.sendEvent(event)
    }
}

/// 編集ツールバーを載せる、キー入力を奪わないウィンドウ
final class ToolbarPanel: OverlayPanel {
    init(contentRect: NSRect) {
        // 影は付けない（上のバーは編集前の操作バーと同じ見た目にしたいが、ウィンドウの影が縁に重なって濃く見えるため。
        // 操作バーのウィンドウも影なし）
        super.init(contentRect: contentRect, hasShadow: false)
        animationBehavior = .none
    }

    // キー入力は画像のウィンドウに残したいので、こちらはキーにならない
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
