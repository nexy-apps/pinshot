import AppKit

/// 録画でカーソルを強調する窓。録画する範囲と同じ大きさの透明な窓を出し、カーソルの下の円と、クリックの波紋を描く。
/// 録画から除かないので、そのまま録画に写る（自分の画面にも見える）。クリックは下に通す。
///
/// 録画ごとに 1 つ作り、必ず close() で終わらせる
/// （画面の更新の知らせ（CADisplayLink）がこれをつかむので、手放すだけでは消えない）
@MainActor
final class CursorHighlightOverlay: NSObject {
    private let window: OverlayPanel
    private let canvas: NSView
    private let circle = CALayer()
    private let style: CursorHighlightStyle
    private var tracker: CursorHighlightTracker
    private var displayLink: CADisplayLink?
    /// 録画に写らない操作パネル（この上のクリックでは波紋を出さない。ドラッグで動くので、場所は毎回読む）
    private weak var panel: NSWindow?
    /// いま円を出している場所（変わったときだけ動かし、止まっている間は画面を描き直さない）
    private var shownCircle: CGPoint?
    private var showsRipples = true

    /// rect（スクリーン座標）に重ねて出す
    init(rect: NSRect, style: CursorHighlightStyle, panel: NSWindow?) {
        self.style = style
        self.panel = panel
        tracker = CursorHighlightTracker(area: rect, typing: style.typing, first: Self.sample(readsKeys: style.typing == .hidden))
        // メニューやほかの窓の上でも見えるように、いちばん上に出す
        window = OverlayPanel(contentRect: rect, level: .screenSaver, hasShadow: false)
        canvas = NSView(frame: NSRect(origin: .zero, size: rect.size))
        super.init()

        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        canvas.wantsLayer = true
        canvas.layer?.masksToBounds = true
        window.contentView = canvas

        let color = style.color.rgba
        Self.shape(circle, diameter: style.size.diameter)
        circle.backgroundColor = color.withAlpha(CursorHighlightStyle.fillOpacity).cgColor
        circle.borderColor = color.withAlpha(CursorHighlightStyle.strokeOpacity).cgColor
        circle.borderWidth = CursorHighlightStyle.strokeWidth
        circle.isHidden = true
        canvas.layer?.addSublayer(circle)

        // 最初のコマから円が写るように、出す前に 1 回描く
        refresh()
        window.orderFrontRegardless()
        // メニューを開いている間・窓を動かしている間も止まらないように、.common で回す
        let link = canvas.displayLink(target: self, selector: #selector(refresh))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    /// これより後のクリックでは、波紋を出さない（「停止」を押してから、録画が止まるまでの間）
    func endRipples() {
        showsRipples = false
    }

    /// 窓を消して、読み取りを止める（何度呼んでもよい）
    func close() {
        displayLink?.invalidate()
        displayLink = nil
        window.orderOut(nil)
    }

    // MARK: - 読み取りと描画

    @objc private func refresh() {
        let output = tracker.update(Self.sample(readsKeys: style.typing == .hidden), excluding: panel?.frame)
        if output.circle != shownCircle {
            shownCircle = output.circle
            // 遅れて動かないよう、位置の変化にアニメーションを付けない
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            circle.isHidden = output.circle == nil
            if let point = output.circle { circle.position = canvasPoint(point) }
            CATransaction.commit()
        }
        if showsRipples, let point = output.ripple { addRipple(at: canvasPoint(point)) }
    }

    /// いまのカーソルの場所と、クリック・キーの回数を読む（比べたら捨てる。記録には残さない）
    private static func sample(readsKeys: Bool) -> CursorSample {
        func count(_ type: CGEventType) -> UInt32 {
            CGEventSource.counterForEventType(.combinedSessionState, eventType: type)
        }
        var sample = CursorSample(
            location: NSEvent.mouseLocation,
            leftClicks: count(.leftMouseDown),
            rightClicks: count(.rightMouseDown)
        )
        if readsKeys {
            sample.keyDowns = count(.keyDown)
            let flags = CGEventSource.flagsState(.combinedSessionState)
            sample.hasCommandOrControl = flags.contains(.maskCommand) || flags.contains(.maskControl)
        }
        return sample
    }

    /// クリックした場所に、広がりながら消える輪を出す
    private func addRipple(at point: CGPoint) {
        let ripple = CALayer()
        Self.shape(ripple, diameter: style.size.diameter)
        ripple.borderColor = style.color.rgba.cgColor
        ripple.borderWidth = CursorHighlightStyle.rippleLineWidth
        ripple.position = point
        // 動きが終わってから外すまでの間に、もう一度見えないように
        ripple.opacity = 0

        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = CursorHighlightStyle.rippleStartScale
        scale.toValue = CursorHighlightStyle.rippleEndScale
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1
        fade.toValue = 0
        let group = CAAnimationGroup()
        group.animations = [scale, fade]
        group.duration = CursorHighlightStyle.rippleDuration
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock { ripple.removeFromSuperlayer() }
        canvas.layer?.addSublayer(ripple)
        ripple.add(group, forKey: "ripple")
        CATransaction.commit()
    }

    private static func shape(_ layer: CALayer, diameter: CGFloat) {
        layer.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
        layer.cornerRadius = diameter / 2
    }

    /// スクリーン座標を、窓の中の座標にする（どちらも左下が原点）
    private func canvasPoint(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x - window.frame.minX, y: point.y - window.frame.minY)
    }
}
