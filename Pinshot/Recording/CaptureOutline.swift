import AppKit

/// 録画している範囲の外側に出す点線の枠。
/// 出すときの動きで範囲の内側にかかることがあるので、録画からも除く（RecordingController）。クリックは下に通す
@MainActor
enum CaptureOutline {
    static func show(around rect: NSRect) -> NSWindow {
        let frame = rect.insetBy(dx: -4, dy: -4)
        let window = OverlayPanel(contentRect: frame, level: .statusBar, hasShadow: false)
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        window.contentView = OutlineView(frame: NSRect(origin: .zero, size: frame.size))
        window.orderFrontRegardless()
        return window
    }

    private final class OutlineView: NSView {

        override func draw(_ dirtyRect: NSRect) {
            let path = NSBezierPath(rect: bounds.insetBy(dx: 1.5, dy: 1.5))
            path.lineWidth = 3
            path.setLineDash([8, 5], count: 2, phase: 0)
            NSColor.systemRed.setStroke()
            path.stroke()
        }
    }
}
