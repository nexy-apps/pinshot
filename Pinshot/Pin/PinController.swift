import AppKit
import Combine

/// 浮かせた画像 1 枚ぶんの操作（拡大縮小・透明度・編集モード・コピー・保存）
@MainActor
final class PinController: NSObject, NSWindowDelegate {
    let panel: PinPanel
    let canvas: PinCanvasView
    let state: EditorState
    let appearance: PinAppearance
    /// ウィンドウの中身（背景を付けるときは背景を描き、その中に画像を置く）
    private let backdrop = PinBackdropView()
    /// いまウィンドウに付けている余白（拡大前のポイント）
    private var appliedPadding: CGFloat = 0
    var onClose: ((PinController) -> Void)?

    /// 編集ツールバー（編集モードの間だけ出す）
    private let toolbar: PinToolbarController
    private(set) var zoom: CGFloat = 1 {
        // 操作バー・ツールバーの拡大率の表示と背景ビューの倍率を同期する
        didSet {
            appearance.zoom = Double(zoom)
            backdrop.zoom = zoom
        }
    }
    private var cancellables = Set<AnyCancellable>()
    /// 実行中の文字読み取り（新しく始めたとき・閉じるときに前のものを止める）
    var textRecognitionTask: Task<Void, Never>?
    var textRecognitionGeneration = 0

    /// この画像だけ最前面の設定を変えているとき（nil なら設定に従う）
    private var onTopOverride: Bool?
    /// どの履歴の画像か（履歴から同じ画像を浮かせたときに、増やさず前に出すため）
    var origin: PinOrigin?

    var isOnTop: Bool { onTopOverride ?? AppSettings.shared.alwaysOnTop }

    /// 閉じた画像を戻すとき・終了後に戻すときに引き継ぐ状態（画像そのものは別に持つ）
    var savedPin: SavedPin {
        SavedPin(
            id: id,
            imageSize: canvas.imageSize,
            frame: contentScreenFrame,
            zoom: zoom,
            opacity: panel.alphaValue,
            snapshot: canvas.snapshot,
            backdrop: state.savedBackdrop,
            onTopOverride: onTopOverride,
            origin: origin
        )
    }

    /// 画像ごとの印（終了・再起動のあとも残すときの、画像のファイル名に使う）
    let id: UUID

    /// restoring: 閉じた画像・終了前の画像を戻すときの状態（書き込み・トリミング・背景・最前面の設定を引き継ぐ）
    init(
        id: UUID = UUID(),
        image: CGImage,
        imageSize: CGSize,
        frame: NSRect,
        zoom: CGFloat = 1,
        opacity: CGFloat? = nil,
        restoring: SavedPin? = nil
    ) {
        self.id = id
        let state = EditorState()
        self.state = state
        let initialOpacity = min(max(opacity ?? AppSettings.shared.defaultOpacity, 0.1), 1)
        self.appearance = PinAppearance(opacity: initialOpacity, zoom: Double(zoom))
        let panel = PinPanel(contentRect: frame)
        self.panel = panel
        self.canvas = PinCanvasView(image: image, imageSize: imageSize, state: state)
        self.toolbar = PinToolbarController(pinPanel: panel, state: state)
        super.init()
        self.zoom = zoom

        if let restoring {
            canvas.restore(restoring.snapshot)
            state.restoreBackdrop(restoring.backdrop)
            onTopOverride = restoring.onTopOverride
            origin = restoring.origin
        }
        canvas.controller = self
        canvas.frame = NSRect(origin: .zero, size: frame.size)
        backdrop.frame = NSRect(origin: .zero, size: frame.size)
        backdrop.autoresizingMask = [.width, .height]
        backdrop.controller = self
        backdrop.content = canvas
        backdrop.zoom = zoom
        backdrop.addSubview(canvas)
        panel.contentView = backdrop
        panel.delegate = self
        // 背景を付ける設定なら、画像の位置はそのままで、まわりに余白を広げる
        applyBackdrop()
        panel.alphaValue = initialOpacity
        applyLevel()

        observeChanges()
    }

    /// 閉じた画像・保存されたセッションから復元する
    convenience init(restoring saved: SavedPin, image: CGImage) {
        self.init(
            id: saved.id,
            image: image,
            imageSize: saved.imageSize,
            frame: saved.frame,
            zoom: saved.zoom,
            opacity: saved.opacity,
            restoring: saved
        )
    }

    /// 編集の状態・設定が変わったら、画像とツールバーに反映する
    private func observeChanges() {
        // @Published は変更前に通知されるので、次の周回で反映する
        state.$tool
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.canvas.toolDidChange() }
            .store(in: &cancellables)
        // 色・太さ・各ツールのオプションを変えたら、入力中の文字・選んでいる書き込みに、変えた項目だけを反映する
        state.styleChange
            .sink { [weak self] aspects in self?.canvas.applyStyleToSelection(aspects: aspects) }
            .store(in: &cancellables)

        // ツールや選択が変わったら、前の説明は消す（消えたボタンの説明が残らないように）。
        // 2 行目も、背景のオプションからツールのオプションに戻す
        Publishers.Merge3(
            state.$tool.dropFirst().map { _ in () },
            state.$selectionTool.dropFirst().map { _ in () },
            state.$isEditingText.dropFirst().filter { $0 }.map { _ in () }
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self] _ in
            HoverHints.shared.hide()
            if self?.state.showsBackdropOptions == true {
                self?.state.showsBackdropOptions = false
            }
        }
        .store(in: &cancellables)
        // 文字の大きさは、入力中の文字にもすぐ反映する
        state.fontSizeChange
            .sink { [weak self] in self?.canvas.fontSizeDidChange() }
            .store(in: &cancellables)
        // ツールバーの大きさが変わる項目（オプション行の出入り・幅の変化）だけを見張って並べ直す
        Publishers.MergeMany([
            state.$tool.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            state.$selectionTool.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            state.$isEditingText.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            state.$showsBackdropOptions.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            state.$backdropDecoration.dropFirst().map(\.isEnabled).removeDuplicates().map { _ in () }.eraseToAnyPublisher(),
            state.$arrowStyle.dropFirst().map(\.hasHeads).removeDuplicates().map { _ in () }.eraseToAnyPublisher(),
            state.$textMarkStyle.dropFirst().map(\.kind).removeDuplicates().map { _ in () }.eraseToAnyPublisher(),
            state.$textStyle.dropFirst().removeDuplicates().map { _ in () }.eraseToAnyPublisher(),
            state.$counterStyle.dropFirst().removeDuplicates().map { _ in () }.eraseToAnyPublisher(),
            state.$fontSize.dropFirst().removeDuplicates().map { _ in () }.eraseToAnyPublisher(),
            state.$nextCounterNumber.dropFirst().removeDuplicates().map { _ in () }.eraseToAnyPublisher(),
        ])
        .receive(on: DispatchQueue.main)
        .sink { [weak self] _ in self?.toolbar.fitSize() }
        .store(in: &cancellables)
        // ツールバーを切り離す・画像に付ける
        state.$isDetached
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.toolbar.applyAttachment() }
            .store(in: &cancellables)

        // この画像に関わる設定（× ボタン・操作バー・影・最前面・背景初期値）が変わったときだけ反映する
        let appSettings = AppSettings.shared
        Publishers.Merge3(
            appSettings.$closeButtonMode.dropFirst().map { _ in () },
            appSettings.$showsQuickActions.dropFirst().map { _ in () },
            appSettings.$annotationShadow.dropFirst().map { _ in () }
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self] _ in self?.canvas.updateChrome() }
        .store(in: &cancellables)

        appSettings.$alwaysOnTop
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.applyLevel() }
            .store(in: &cancellables)

        appSettings.$exportDecoration
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] decoration in self?.state.followBackdropSettings(decoration) }
            .store(in: &cancellables)

        // 背景の有無・見た目が変わったら反映する（ツールバー・右クリック・設定のどれから変えても）
        state.$backdropDecoration
            .dropFirst()
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.applyBackdrop() }
            .store(in: &cancellables)
        state.$backdropDecoration
            .map(\.isEnabled)
            .dropFirst()
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] shown in
                self?.canvas.showHUD(shown ? String(localized: "背景を付けました（書き出しも同じ見た目）") : String(localized: "背景を外しました"))
            }
            .store(in: &cancellables)
    }

    // MARK: - 背景（書き出しと同じ見た目を、画面の上でも見せる）

    /// この画像に背景を付けて表示・書き出すか
    var showsBackdrop: Bool { state.backdropShown }

    /// 背景を付けたときの余白を含めた、画像の大きさ（拡大前のポイント）
    private var paddedContentSize: CGSize {
        let size = canvas.contentSize
        return CGSize(width: size.width + appliedPadding * 2, height: size.height + appliedPadding * 2)
    }

    /// 画像（キャンバス）の画面上の位置（背景の余白を除いた部分）
    var contentScreenFrame: NSRect {
        panel.frame.insetBy(dx: appliedPadding * zoom, dy: appliedPadding * zoom)
    }

    /// 背景の有無・見た目を反映する。画像の位置は動かさず、まわりの余白だけを広げたり縮めたりする
    private func applyBackdrop() {
        let decoration = state.backdropDecoration
        let newPadding = showsBackdrop ? decoration.padding.points : 0
        let contentFrame = contentScreenFrame
        backdrop.decoration = showsBackdrop ? decoration : nil
        guard abs(newPadding - appliedPadding) > 0.01 else {
            backdrop.needsLayout = true
            return
        }
        appliedPadding = newPadding
        panel.setFrame(contentFrame.insetBy(dx: -newPadding * zoom, dy: -newPadding * zoom), display: true)
        backdrop.needsLayout = true
        relayoutAttachedParts()
    }

    func setBackdropShown(_ shown: Bool) {
        state.setBackdropShown(shown)
    }

    /// 最前面に出すかどうかを、ウィンドウの階層に反映する
    private func applyLevel() {
        let level: NSWindow.Level = isOnTop ? .floating : .normal
        guard panel.level != level else { return }
        panel.level = level
        toolbar.updateLevel()
        // 画像の外に出している部品も、同じ階層にそろえる
        canvas.updateChrome()
    }

    func setOnTop(_ onTop: Bool) {
        onTopOverride = onTop == AppSettings.shared.alwaysOnTop ? nil : onTop
        applyLevel()
        panel.orderFrontRegardless()
        canvas.showHUD(onTop ? String(localized: "最前面に表示") : String(localized: "最前面表示をオフにしました"))
    }

    func bringToFront() {
        panel.orderFrontRegardless()
        // 画面に出たので、閉じるボタン・操作バーを出し直す（マウスを乗せる前から、設定どおりに出す）
        canvas.updateChrome()
    }

    func show() {
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(canvas)
        canvas.updateChrome()
    }

    func close() {
        textRecognitionTask?.cancel()
        textRecognitionTask = nil
        canvas.commitPendingText()
        canvas.textResultPopover?.close()
        toolbar.hide()
        canvas.hideOutsideParts()
        panel.close()
    }

    func windowWillClose(_ notification: Notification) {
        onClose?(self)
    }

    func windowDidResignKey(_ notification: Notification) {
        // space を押したままほかへ移ると keyUp が届かないので、押していない状態に戻す
        canvas.releaseHeldKeys()
    }

    func windowDidChangeScreen(_ notification: Notification) {
        // 別の画面へ動かしたら、ツールバーをその画面に収まる位置に置き直す
        toolbar.layout()
    }

    /// ドラッグで動かし終えたとき
    func windowDidFinishMoving() {
        relayoutAttachedParts()
    }

    func windowDidMove(_ notification: Notification) {
        relayoutAttachedParts()
    }

    func windowDidResize(_ notification: Notification) {
        relayoutAttachedParts()
    }

    /// 動かしている間・拡大縮小したときに、ツールバーと操作バーを置き直す
    /// （画像の下に余白がなくなったら、画面のいちばん下へ移す）
    private func relayoutAttachedParts() {
        toolbar.layout()
        canvas.repositionOutsideParts()
    }

    // MARK: - 編集モード

    func toggleEditing() {
        setEditing(!state.isEditing)
    }

    func setEditing(_ editing: Bool) {
        guard state.isEditing != editing else { return }
        if !editing {
            canvas.cancelInteraction()
            canvas.commitPendingText()
        }
        state.isEditing = editing
        if editing {
            // アプリ全体は前に出さない（ほかの画像まで前に出てしまうため）。この画像のウィンドウだけをキーにする
            toolbar.show(actions: makeToolbarActions(), appearance: appearance)
            panel.makeKey()
            panel.makeFirstResponder(canvas)
        } else {
            toolbar.hide()
        }
        canvas.toolDidChange()
        canvas.updateChrome()
        canvas.showHUD(editing ? String(localized: "編集モード") : String(localized: "編集を終えました"))
    }

    /// 履歴のウィンドウを開く（編集中なら、開くときに編集を終える。CaptureHistoryWindowController.show が行う）
    func openHistory() {
        CaptureHistoryWindowController.shared.show()
    }

    /// よく使う操作（操作バー・ツールバー共通）
    func makeQuickActions() -> PinQuickActions {
        PinQuickActions(
            setOpacity: { [weak self] value in self?.setOpacity(CGFloat(value)) },
            setZoom: { [weak self] value in self?.setZoom(CGFloat(value)) },
            copy: { [weak self] in self?.copyToPasteboard() },
            save: { [weak self] in self?.save() },
            copyText: { [weak self] in self?.copyRecognizedText() },
            copyLink: { [weak self] in self?.uploadAndCopyLink() },
            more: { [weak self] in self?.showMoreMenu() },
            openHistory: { [weak self] in self?.openHistory() },
            move: { [weak self] in self?.moveWithHandle() },
            endMove: { [weak self] in self?.endMoveWithHandle() }
        )
    }

    private func makeToolbarActions() -> ToolbarActions {
        ToolbarActions(
            quick: makeQuickActions(),
            undo: { [weak self] in self?.canvas.undo() },
            redo: { [weak self] in self?.canvas.redo() },
            done: { [weak self] in self?.setEditing(false) },
            setTextMarkLinePosition: { [weak self] position in
                self?.state.setTextMarkLinePosition(position)
                self?.canvas.unifyTextMarkLinePosition(position)
            }
        )
    }

    /// 操作バーの「…」のメニュー（右クリックと同じもの）を、マウスの位置に開く
    func showMoreMenu() {
        makeContextMenu().popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    // MARK: - 移動

    /// ドラッグでウィンドウを動かし、終了後に付随部品の位置とカーソルを戻す
    func dragWindow(with event: NSEvent) {
        HoverRole.movable.draggingCursor.set()
        panel.performDrag(with: event)
        windowDidFinishMoving()
        canvas.updateCursor()
        backdrop.updateCursorIfOutsideContent()
    }

    /// 操作バーの ✙ のドラッグで動かす（編集中でツールバーを切り離しているときはツールバーだけ、そのほかは画像ごと）
    func moveWithHandle() {
        toolbar.moveWithMouse()
    }

    func endMoveWithHandle() {
        toolbar.endMoveWithMouse()
        windowDidFinishMoving()
    }

    /// 矢印キーで少しずつ動かす
    func moveBy(dx: CGFloat, dy: CGFloat) {
        let origin = panel.frame.origin
        panel.setFrameOrigin(NSPoint(x: origin.x + dx, y: origin.y + dy))
        relayoutAttachedParts()
    }

    /// 画面から外れていたら、見える画面の中に戻す（ディスプレイを外したときなど）
    func ensureOnScreen() {
        canvas.commitPendingText()
        let frame = panel.frame
        let visibleScreens = NSScreen.screens.map(\.visibleFrame)
        let isVisible = visibleScreens.contains { $0.intersection(frame).width >= 40 && $0.intersection(frame).height >= 40 }
        guard !isVisible, let target = NSScreen.main?.visibleFrame ?? visibleScreens.first else { return }

        // 画面より大きければ縮める
        let fit = min(1, target.width * 0.9 / frame.width, target.height * 0.9 / frame.height)
        if fit < 1 {
            zoom *= fit
        }
        let size = NSSize(width: frame.width * fit, height: frame.height * fit)
        panel.setFrame(
            NSRect(x: target.midX - size.width / 2, y: target.midY - size.height / 2, width: size.width, height: size.height),
            display: true
        )
        relayoutAttachedParts()
    }

    // MARK: - 拡大縮小・トリミング・透明度

    private var minZoom: CGFloat {
        let size = canvas.contentSize
        return max(0.05, 24 / max(min(size.width, size.height), 1))
    }

    private static let maxZoom: CGFloat = 8

    private func clampedZoom(_ value: CGFloat) -> CGFloat {
        min(max(value, minZoom), Self.maxZoom)
    }

    func zoom(by factor: CGFloat, around anchor: NSPoint) {
        setZoom(zoom * factor, around: anchor)
    }

    /// 拡大率を value にする（anchor（スクリーン座標）の位置を動かさない。nil なら画像の真ん中）
    func setZoom(_ value: CGFloat, around anchor: NSPoint? = nil) {
        let newZoom = clampedZoom(value)
        guard abs(newZoom - zoom) > 0.0001 else { return }
        let frame = panel.frame
        applyZoom(newZoom, anchor: anchor ?? NSPoint(x: frame.midX, y: frame.midY), baseFrame: frame)
    }

    /// ツールバーのつまみで画像を動かしている最中か（その間は、画像の上でもカーソルをつかんだ手のままにする）
    var isMovingWithToolbarHandle: Bool { toolbar.isMovingWithHandle }

    func resetZoom() {
        setZoom(1)
    }

    /// 端のドラッグで大きさを変える（縦横比を保ち、反対側の端は動かさない）
    func resize(with drag: EdgeResizeDrag) {
        let target = drag.target()
        let newZoom = clampedZoom(target.width / max(paddedContentSize.width, 1))
        applyZoom(newZoom, anchor: target.anchor, baseFrame: drag.startFrame)
    }

    /// anchor（スクリーン座標）の位置が動かないように大きさを変える
    private func applyZoom(_ newZoom: CGFloat, anchor: NSPoint, baseFrame: NSRect) {
        // 入力中の文字は、いまの拡大率で大きさを決めているので、先に確定する
        canvas.commitPendingText()
        let fx = (anchor.x - baseFrame.minX) / baseFrame.width
        let fy = (anchor.y - baseFrame.minY) / baseFrame.height
        let size = paddedContentSize
        let newSize = CGSize(width: size.width * newZoom, height: size.height * newZoom)
        let origin = NSPoint(x: anchor.x - fx * newSize.width, y: anchor.y - fy * newSize.height)
        zoom = newZoom
        panel.setFrame(NSRect(origin: origin, size: newSize), display: true)
        relayoutAttachedParts()
        canvas.showHUD(newZoom.percentText)
    }

    /// トリミングの範囲が変わったら、画面上で絵が動かないようにウィンドウの位置と大きさを合わせる
    func cropDidChange(from old: CGRect, to new: CGRect) {
        let frame = panel.frame
        let x = frame.minX + (new.minX - old.minX) * zoom
        let top = frame.maxY - (new.minY - old.minY) * zoom
        let size = NSSize(width: (new.width + appliedPadding * 2) * zoom, height: (new.height + appliedPadding * 2) * zoom)
        panel.setFrame(NSRect(x: x, y: top - size.height, width: size.width, height: size.height), display: true)
        relayoutAttachedParts()
    }

    /// showsHUD: 「不透明度 80%」を出す（戻すときなど、出さないこともある）
    func setOpacity(_ value: CGFloat, showsHUD: Bool = true) {
        panel.alphaValue = min(max(value, 0.1), 1)
        appearance.opacity = Double(panel.alphaValue)
        guard showsHUD else { return }
        canvas.showHUD(String(localized: "不透明度 \(panel.alphaValue.percentText)"), progress: Double(panel.alphaValue))
    }

    func adjustOpacity(by delta: CGFloat) {
        setOpacity(panel.alphaValue + delta)
    }
}
