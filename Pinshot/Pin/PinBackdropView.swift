import AppKit

/// 浮かせた画像のウィンドウの中身。背景を付けるときは、書き出しと同じ背景（余白・背景色・角丸・影）を描き、
/// その中に画像（キャンバス）を置く。背景を付けないときは、画像がウィンドウいっぱいになる
final class PinBackdropView: NSView {
    weak var controller: PinController?
    /// 中に置く画像（キャンバス）
    weak var content: NSView? {
        didSet { content?.wantsLayer = true }
    }

    /// 付ける背景（nil なら付けない）
    var decoration: ExportDecoration? {
        didSet {
            needsLayout = true
            needsDisplay = true
        }
    }

    /// いまの拡大率（余白・角丸・影も一緒に拡大する）
    var zoom: CGFloat = 1 {
        didSet {
            needsLayout = true
            needsDisplay = true
        }
    }

    /// 外側の端をつかんで大きさを変えている間の状態
    private var edgeResize: EdgeResizeDrag?

    override var isOpaque: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// 画像のまわりの余白（画面上のポイント）
    var inset: CGFloat { (decoration?.padding.points ?? 0) * zoom }

    override func layout() {
        super.layout()
        guard let content else { return }
        content.frame = bounds.insetBy(dx: inset, dy: inset)
        // 背景を付けるときは、書き出しと同じく画像の角を丸める
        let radius = decoration?.cornerRadius(for: content.frame, scale: zoom) ?? 0
        content.layer?.cornerRadius = radius
        content.layer?.masksToBounds = radius > 0
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let decoration, let ctx = NSGraphicsContext.current?.cgContext else { return }

        // 書き出しと同じ描き方（ExportDecoration）で、背景と、画像の下に落とす影を描く
        decoration.drawBackground(in: ctx, rect: bounds)
        if let content {
            decoration.drawShadow(in: ctx, imageRect: content.frame, scale: zoom)
        }
    }

    // MARK: - 余白の部分の操作（画像の上の操作はキャンバスが受ける）

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        resetTrackingArea([.mouseMoved, .cursorUpdate])
    }

    private var edgeZone: CGFloat { max(6, min(10, inset / 2)) }

    private func cursor(at point: NSPoint) -> NSCursor? {
        // 画像の上は、キャンバスがカーソルを決める
        if let content, content.frame.contains(point) { return nil }
        let edges = ResizeEdges.at(point, in: bounds, zone: edgeZone, flipped: false)
        return edges.isEmpty ? HoverRole.movable.cursor : edges.cursor
    }

    override func mouseMoved(with event: NSEvent) {
        backdropCursor(at: convert(event.locationInWindow, from: nil))?.set()
    }

    override func cursorUpdate(with event: NSEvent) {
        backdropCursor(at: convert(event.locationInWindow, from: nil))?.set()
    }

    /// ツールバーのつまみで画像を動かしている間は、つかんだ手のままにする
    private func backdropCursor(at point: NSPoint) -> NSCursor? {
        if edgeResize != nil { return nil }
        if controller?.isMovingWithToolbarHandle == true { return HoverRole.movable.draggingCursor }
        // 重なったツールバー・操作バーの上では、そちらのボタンがカーソルを決める
        guard isWindowFrontmostUnderMouse else { return nil }
        return cursor(at: point)
    }

    /// ドラッグ移動・リサイズ終了後に、余白上にあるカーソルを復元する
    func updateCursorIfOutsideContent() {
        guard let window else { return }
        let point = convert(window.mouseLocationOutsideOfEventStream, from: nil)
        backdropCursor(at: point)?.set()
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        // 背景の外側の端をつかんだら、大きさを変える
        let edges = ResizeEdges.at(point, in: bounds, zone: edgeZone, flipped: false)
        if let drag = EdgeResizeDrag(edges: edges, window: window) {
            edgeResize = drag
            return
        }
        if event.clickCount == 2 {
            controller?.setEditing(true)
            return
        }
        controller?.dragWindow(with: event)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let edgeResize else { return }
        controller?.resize(with: edgeResize)
    }

    override func mouseUp(with event: NSEvent) {
        guard edgeResize != nil else { return }
        edgeResize = nil
        if let cursor = backdropCursor(at: convert(event.locationInWindow, from: nil)) {
            cursor.set()
        } else {
            controller?.canvas.updateCursor()
        }
    }

    override func scrollWheel(with event: NSEvent) {
        content?.scrollWheel(with: event)
    }

    override func magnify(with event: NSEvent) {
        content?.magnify(with: event)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        controller?.makeContextMenu()
    }
}
