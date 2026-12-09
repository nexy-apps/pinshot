import AppKit

extension PinCanvasView {
    // MARK: - マウス

    override func mouseDown(with event: NSEvent) {
        let viewPoint = convert(event.locationInWindow, from: nil)
        let point = imagePoint(viewPoint)

        // 文字の入力を終わらせたクリックは、確定するだけにする（同じクリックで新しい入力欄・番号などを作らない）。
        // ウィンドウは mouseDown を送る前に入力先をこのビューへ移すので、ここに来たときには入力はもう終わっている
        if let timestamp = textEndingClickTimestamp {
            textEndingClickTimestamp = nil
            if timestamp == event.timestamp { return }
        }

        // 書いた文字をダブルクリックすると直せる
        if textField == nil, event.clickCount == 2, let index = hitAnnotation(at: point), annotations[index].isText {
            if !state.isEditing { controller?.setEditing(true) }
            beginReEdit(at: index, caretAt: event.locationInWindow)
            return
        }

        // 文字の入力中にほかをクリックしたら、入力を確定するだけ
        if textField != nil {
            window?.makeFirstResponder(self)
            return
        }

        // 文字を読み取る範囲を選んでいるときは、ドラッグで範囲を決める（画像の移動・描くことはしない）
        if isPickingTextRegion {
            interaction = .pickTextRegion(start: point, draft: CGRect(origin: point, size: .zero))
            needsDisplay = true
            return
        }

        // 選んだ書き込みのつまみをつかんだら、形を直す
        if state.isEditing, let handle = handle(at: viewPoint), let index = selectedIndex {
            interaction = .handleDrag(handle: handle, original: annotations[index], changed: false)
            document.beginChange()
            updateSelectionBar()
            return
        }

        // 端をつかんだら大きさを変える
        if let drag = EdgeResizeDrag(edges: resizeEdges(at: viewPoint), window: window) {
            interaction = .edgeResize(drag)
            return
        }

        let flags = event.modifierFlags
        if !state.isEditing {
            if event.clickCount == 2 {
                // ダブルクリックで編集モードに入る（編集中のダブルクリックでは終わらない）
                controller?.setEditing(true)
            } else if flags.contains(.option) {
                // ⌥ を押しながらのドラッグで、画像をほかのアプリへ渡す
                beginDragOut(with: event)
            } else {
                moveWindow(with: event)
            }
            return
        }

        // 編集中でも、⌘ か space を押しながらのドラッグは画像の移動
        if flags.contains(.command) || isSpaceHeld {
            moveWindow(with: event)
            return
        }

        switch state.tool {
        case .select:
            if let index = hitAnnotation(at: point) {
                let id = annotations[index].id
                if flags.contains(.shift) {
                    // shift + クリックで、選択に足す・外す
                    if let position = selection.firstIndex(of: id) {
                        selection.remove(at: position)
                    } else {
                        selection.append(id)
                    }
                    needsDisplay = true
                    return
                }
                if !selection.contains(id) {
                    select(index)
                }
                HoverRole.movable.draggingCursor.set()
                let originals = Dictionary(uniqueKeysWithValues: selectedIndices.map { (annotations[$0].id, annotations[$0]) })
                interaction = .moveSelection(start: point, originals: originals, moved: false)
                document.beginChange()
                updateSelectionBar()
            } else {
                // 何もない所のドラッグは画像の移動
                selectedID = nil
                needsDisplay = true
                moveWindow(with: event)
            }
        case .text:
            if let index = hitAnnotation(at: point), annotations[index].isText {
                // 書いた文字をクリックしたら、その文字を直す（新しい入力欄を重ねない）
                beginReEdit(at: index, caretAt: event.locationInWindow)
            } else {
                beginTextInput(at: point, runs: [], color: state.drawColor, style: state.textStyle)
            }
        case .counter:
            addCounter(at: point)
        case .pen:
            interaction = .drawAnnotation(start: point, draft: makeAnnotation(.pen([point])))
        case .highlight:
            let draft = Annotation(shape: .highlight([point]), color: state.drawColor, lineWidth: state.lineWidth(for: .highlight))
            interaction = .drawAnnotation(start: point, draft: draft)
        case .textMark:
            beginTextMark(at: point)
        case .crop:
            interaction = .crop(start: point, draft: CGRect(origin: point, size: .zero))
        case .rectangle, .ellipse, .arrow, .spotlight, .mosaic, .blur:
            selectedID = nil
            if let draft = makeAnnotation(from: point, to: point) {
                interaction = .drawAnnotation(start: point, draft: draft)
            }
        }
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        switch interaction {
        case .idle:
            return
        case .edgeResize(let drag):
            controller?.resize(with: drag)
        case .pickTextRegion(let start, _):
            let point = imagePoint(for: event)
            interaction = .pickTextRegion(start: start, draft: CGRect(corner: start, point))
            needsDisplay = true
        case .handleDrag(let handle, let original, let changed):
            let point = imagePoint(for: event)
            let updated = dragHandle(handle, original: original, to: point, event: event)
            interaction = .handleDrag(handle: handle, original: original, changed: changed || updated)
        case .moveSelection(let start, let originals, _):
            let point = imagePoint(for: event)
            guard !originals.isEmpty else { return }
            let delta = CGVector(dx: point.x - start.x, dy: point.y - start.y)
            for original in originals.values {
                document.replace(original.translated(by: delta))
            }
            interaction = .moveSelection(start: start, originals: originals, moved: true)
            needsDisplay = true
        case .crop(let start, _):
            let point = imagePoint(for: event)
            interaction = .crop(start: start, draft: CGRect(corner: start, point))
            needsDisplay = true
        case .drawTextMark:
            dragTextMark(to: imagePoint(for: event))
        case .drawAnnotation(let start, var draft):
            let point = imagePoint(for: event)
            if case .pen(var points) = draft.shape {
                points.append(point)
                draft.shape = .pen(points)
            } else if case .highlight(var points) = draft.shape {
                if event.modifierFlags.contains(.shift) {
                    // shift を押している間は、まっすぐ（45° ごと）に引く
                    points = [start, constrained(point, from: start, event: event)]
                } else {
                    points.append(point)
                }
                draft.shape = .highlight(points)
            } else if let next = makeAnnotation(from: start, to: constrained(point, from: start, event: event)) {
                draft = next
            }
            interaction = .drawAnnotation(start: start, draft: draft)
            needsDisplay = true
        }
    }

    override func mouseUp(with event: NSEvent) {
        let current = interaction
        interaction = .idle

        switch current {
        case .idle:
            return
        case .edgeResize:
            updateCursor()
        case .handleDrag(_, _, let changed):
            document.endChange(keep: changed)
            if changed { historyChanged() }
            updateSelectionBar()
            updateCursor()
        case .moveSelection(_, _, let moved):
            document.endChange(keep: moved)
            if moved { historyChanged() }
            updateSelectionBar()
            updateCursor()
        case .pickTextRegion(_, let draft):
            endPickingTextRegion()
            // ドラッグせずにクリックしただけなら、見えている範囲すべてを読む
            let region = draft.width >= 4 && draft.height >= 4 ? draft : nil
            controller?.copyRecognizedText(in: region)
        case .crop(_, let draft):
            applyCrop(draft)
            needsDisplay = true
        case .drawAnnotation(_, let annotation), .drawTextMark(_, _, let annotation):
            defer {
                needsDisplay = true
                updateCursor()
            }
            guard annotation.isMeaningful else { return }
            commit(annotation)
            if !annotation.editHandles.isEmpty {
                selectedID = annotation.id
            }
        }
    }

    // MARK: - つまみ（描いたあとに形を直す）

    /// viewPoint の近くにある、選んだ書き込みのつまみ
    func handle(at viewPoint: NSPoint) -> EditHandle? {
        guard let index = selectedIndex else { return nil }
        let reach: CGFloat = 7
        for (handle, point) in annotations[index].editHandles {
            let p = viewRect(CGRect(origin: point, size: .zero)).origin
            if abs(p.x - viewPoint.x) <= reach, abs(p.y - viewPoint.y) <= reach {
                return handle
            }
        }
        return nil
    }

    private func dragHandle(_ handle: EditHandle, original: Annotation, to point: CGPoint, event: NSEvent) -> Bool {
        guard document.index(of: original.id) != nil else { return false }
        var updated = original
        switch handle {
        case .arrowStart, .arrowEnd:
            guard case .arrow(let from, let to, let style) = original.shape else { return false }
            let fixed = handle == .arrowStart ? to : from
            // shift で 45° ごとにそろえる
            let moved = event.modifierFlags.contains(.shift) ? point.snappedTo45(from: fixed) : point
            updated.shape = handle == .arrowStart
                ? .arrow(from: moved, to: to, style: style)
                : .arrow(from: from, to: moved, style: style)
        case .rect(let edges):
            guard let rect = original.editableRect else { return false }
            var minX = rect.minX
            var maxX = rect.maxX
            var minY = rect.minY
            var maxY = rect.maxY
            if edges.contains(.left) { minX = point.x }
            if edges.contains(.right) { maxX = point.x }
            if edges.contains(.top) { minY = point.y }
            if edges.contains(.bottom) { maxY = point.y }
            updated = original.withEditableRect(CGRect(corner: CGPoint(x: minX, y: minY), CGPoint(x: maxX, y: maxY)))
        }
        guard updated.isMeaningful else { return false }
        document.replace(updated)
        needsDisplay = true
        return true
    }

    /// 画像（ウィンドウ）をドラッグで動かす
    private func moveWindow(with event: NSEvent) {
        controller?.dragWindow(with: event)
    }

    /// shift を押しているときは、四角・楕円・モザイク・ぼかし・注目は正方形・正円、矢印・蛍光ペンは 45° 単位にそろえる
    private func constrained(_ point: CGPoint, from start: CGPoint, event: NSEvent) -> CGPoint {
        guard event.modifierFlags.contains(.shift) else { return point }
        let dx = point.x - start.x
        let dy = point.y - start.y
        switch state.tool {
        case .rectangle, .ellipse, .mosaic, .blur, .spotlight:
            let side = max(abs(dx), abs(dy))
            return CGPoint(x: start.x + (dx < 0 ? -side : side), y: start.y + (dy < 0 ? -side : side))
        case .arrow, .highlight:
            return point.snappedTo45(from: start)
        case .select, .pen, .textMark, .text, .counter, .crop:
            return point
        }
    }

    private func makeAnnotation(_ shape: Annotation.Shape) -> Annotation {
        Annotation(shape: shape, color: state.drawColor, lineWidth: state.lineWidth(for: state.tool))
    }

    /// start から end までドラッグして描く書き込み（ドラッグで描くツールでなければ nil）
    private func makeAnnotation(from start: CGPoint, to end: CGPoint) -> Annotation? {
        let shape: Annotation.Shape
        switch state.tool {
        case .rectangle: shape = .rectangle(CGRect(corner: start, end), style: state.rectangleStyle)
        case .ellipse: shape = .ellipse(CGRect(corner: start, end), style: state.ellipseStyle)
        case .arrow: shape = .arrow(from: start, to: end, style: state.arrowStyle)
        case .mosaic: shape = .mosaic(CGRect(corner: start, end))
        case .blur: shape = .blur(CGRect(corner: start, end))
        case .spotlight: shape = .spotlight(CGRect(corner: start, end))
        // 押したときに別の描き方を始めるツール（mouseDown）
        case .select, .pen, .highlight, .textMark, .text, .counter, .crop: return nil
        }
        return makeAnnotation(shape)
    }

    // MARK: - 番号

    private func addCounter(at point: CGPoint) {
        commit(Annotation(
            shape: .counter(document.nextCounterNumber, center: point, radius: state.counterSize.radius, style: state.counterStyle),
            color: state.drawColor,
            lineWidth: 0
        ))
    }

    // MARK: - トリミング

    private func applyCrop(_ draft: CGRect) {
        guard let old = document.crop(to: draft) else { return }
        controller?.cropDidChange(from: old, to: cropRect)
        historyChanged()
        showHUD(String(localized: "トリミングしました（⌘Z で戻す）"))
    }

    override func scrollWheel(with event: NSEvent) {
        commitPendingText()
        let raw = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY * 0.01 : event.scrollingDeltaY * 0.1
        guard raw != 0 else { return }
        if event.modifierFlags.contains(.option) || event.modifierFlags.contains(.command) {
            // ⌘ か ⌥ を押しながらスクロールで不透明度
            controller?.adjustOpacity(by: raw)
        } else {
            // 拡大縮小は、ゆっくり変わるよう不透明度の 1/3 の速さにする
            let zoomDelta = raw / 3
            controller?.zoom(by: min(max(1 + zoomDelta, 0.85), 1.15), around: NSEvent.mouseLocation)
        }
    }

    override func magnify(with event: NSEvent) {
        commitPendingText()
        controller?.zoom(by: 1 + event.magnification, around: NSEvent.mouseLocation)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        commitPendingText()
        return controller?.makeContextMenu()
    }

    // MARK: - ドラッグ＆ドロップで書き出す

    private func beginDragOut(with event: NSEvent) {
        guard
            let output = controller?.exportImage(),
            let png = ImageExporter.pngData(output.image, pointSize: output.pointSize)
        else { return }
        let image = output.image

        // Finder や Slack などにファイルとして渡せるよう、ドラッグごとに固有の一時フォルダを作って PNG を書く
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("Pinshot-Drag-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(ImageExporter.defaultFileName())
            try png.write(to: url)

            let item = NSPasteboardItem()
            item.setString(url.absoluteString, forType: .fileURL)
            item.setData(png, forType: .png)

            let draggingItem = NSDraggingItem(pasteboardWriter: item)
            let previewSize = bounds.size.fittingLongestSide(160)
            let p = convert(event.locationInWindow, from: nil)
            draggingItem.setDraggingFrame(
                NSRect(
                    x: p.x - previewSize.width / 2,
                    y: p.y - previewSize.height / 2,
                    width: previewSize.width,
                    height: previewSize.height
                ),
                contents: NSImage(cgImage: image, size: previewSize)
            )
            activeDragFolder = folder
            beginDraggingSession(with: [draggingItem], event: event, source: self)
        } catch {
            try? FileManager.default.removeItem(at: folder)
        }
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        .copy
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        guard let folder = activeDragFolder else { return }
        activeDragFolder = nil
        if operation.isEmpty {
            try? FileManager.default.removeItem(at: folder)
            return
        }
        // ドロップ先アプリが fileURL のコピーを終えるのを待ってから消す
        Task.detached {
            try? await Task.sleep(for: .seconds(60))
            try? FileManager.default.removeItem(at: folder)
        }
    }
}
