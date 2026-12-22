import AppKit

extension PinCanvasView {
    // MARK: - 文字マーカー（文字の位置に合わせて引く）

    /// 画像の文字の位置を調べておく（画像 1 枚につき 1 回。書き込みは見ず、元の画像で読む）。
    /// 文字マーカーを選んだときに始め、ドラッグする前に終えておく
    func prepareTextMarkLines() {
        guard textMarkLines == nil, !isFindingTextMarkLines else { return }
        isFindingTextMarkLines = true
        let image = baseImage
        let size = imageSize
        Task { @MainActor [weak self] in
            let recognized = await TextRecognizer.recognizeLines(image)
            // 画素を見て、文字の線がある高さに合わせる（Vision の範囲のままだと下にずれる）。重いので裏で行う
            let lines = await Task.detached(priority: .userInitiated) {
                TextInk.fitted(TextMarkLayout.lines(from: recognized, imageSize: size), image: image, imageSize: size)
            }.value
            guard let self else { return }
            self.isFindingTextMarkLines = false
            self.textMarkLines = lines
            if lines.isEmpty, self.state.isEditing, self.state.tool == .textMark {
                self.showHUD(String(localized: "文字が見つかりませんでした（直線として引けます）"))
            }
            // 調べている間にドラッグを始めていたら、文字に合わせ直す
            self.updateTextMarkDraft()
        }
    }

    func beginTextMark(at point: CGPoint) {
        prepareTextMarkLines()
        if isFindingTextMarkLines { showHUD(String(localized: "文字の場所を調べています…")) }
        selectedID = nil
        let draft = Annotation(
            shape: .textMark([], style: state.textMarkStyle),
            color: state.drawColor,
            lineWidth: state.lineWidth(for: .textMark)
        )
        interaction = .drawTextMark(start: point, end: point, draft: draft)
    }

    func dragTextMark(to point: CGPoint) {
        guard case .drawTextMark(let start, _, let draft) = interaction else { return }
        interaction = .drawTextMark(start: start, end: point, draft: draft)
        updateTextMarkDraft()
    }

    /// 引いている途中の文字マーカーを、いまの文字の位置に合わせて作り直す
    func updateTextMarkDraft() {
        guard case .drawTextMark(let start, let end, var draft) = interaction,
              case .textMark(_, let style) = draft.shape else { return }
        let lines = textMarkLines ?? []
        draft.shape = .textMark(
            TextMarkLayout.rects(from: start, to: end, lines: lines, fallbackHeight: typicalLineHeight(lines)),
            style: style
        )
        interaction = .drawTextMark(start: start, end: end, draft: draft)
        needsDisplay = true
    }

    /// 線の位置を、この画像のすべての文字マーカーでそろえる（1 回で元に戻せる）。
    /// 線の位置は 1 枚の中でばらばらだと見苦しいので、選んでいるものだけでなく全体を変える
    func unifyTextMarkLinePosition(_ position: TextMarkLinePosition) {
        let targets = annotations.compactMap { annotation -> Annotation? in
            guard case .textMark(let rects, var style) = annotation.shape, style.linePosition != position else { return nil }
            style.linePosition = position
            var changed = annotation
            changed.shape = .textMark(rects, style: style)
            return changed
        }
        guard !targets.isEmpty else { return }
        document.beginChange()
        targets.forEach { document.replace($0) }
        document.endChange(keep: true)
        historyChanged()
        showHUD(String(localized: "線の位置：\(String(localized: position.label))（すべての文字マーカー）"))
    }

    /// 文字のない所でまっすぐ引くときの高さ（画像の文字の行の高さの真ん中。文字がなければ 18）
    private func typicalLineHeight(_ lines: [TextLineBoxes]) -> CGFloat {
        let heights = lines.map(\.box.height).sorted()
        return heights.isEmpty ? 18 : heights[heights.count / 2]
    }
}
