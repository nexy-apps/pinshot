import XCTest

/// 書き込みのデータ（当たり判定・移動・スタイルの反映・文字の大きさ・保存形式）
final class AnnotationTests: XCTestCase {
    private func style(color: RGBAColor = .blue, width: CGFloat = 9, opacity: CGFloat = 1) -> EditorStyle {
        var arrow = ArrowStyle()
        arrow.startHead = true
        return EditorStyle(
            color: color,
            lineWidths: [.rectangle: width, .arrow: width],
            rectangle: ShapeStyle(),
            ellipse: ShapeStyle(),
            arrow: arrow,
            counterSize: .large,
            counter: CounterStyle(),
            text: TextStyle(),
            textMark: TextMarkStyle(),
            opacity: opacity
        )
    }

    private let arrow = Annotation(
        shape: .arrow(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 110, y: 10), style: ArrowStyle()),
        color: .red.withAlpha(0.5),
        lineWidth: 4
    )

    func testRestyleOnlyChangesRequestedAspects() {
        let recolored = arrow.restyled(with: style(), aspects: .color)
        // 色だけが変わり、不透明度・太さ・矢じりは元のまま
        XCTAssertEqual(recolored.color, RGBAColor.blue.withAlpha(0.5))
        XCTAssertEqual(recolored.lineWidth, 4)
        XCTAssertEqual(recolored.shape, arrow.shape)

        let widened = arrow.restyled(with: style(), aspects: .lineWidth)
        XCTAssertEqual(widened.lineWidth, 9)
        XCTAssertEqual(widened.color, arrow.color)
    }

    func testLineWidthAppliesOnlyToTheSameTool() {
        XCTAssertEqual(arrow.restyled(with: style(), aspects: .lineWidth, lineWidthTool: .rectangle).lineWidth, 4)
        XCTAssertEqual(arrow.restyled(with: style(), aspects: .lineWidth, lineWidthTool: .arrow).lineWidth, 9)
    }

    func testEffectsIgnoreStyle() {
        let mosaic = Annotation(shape: .mosaic(CGRect(x: 0, y: 0, width: 50, height: 50)), color: .red, lineWidth: 0)
        XCTAssertEqual(mosaic.restyled(with: style()), mosaic)
    }

    func testRestyleSeparatesTextMarkAndLinePosition() {
        let initialMark = TextMarkStyle(kind: .highlight, padding: .small, linePosition: .high)
        let mark = Annotation(
            shape: .textMark([CGRect(x: 10, y: 10, width: 60, height: 14)], style: initialMark),
            color: .red,
            lineWidth: 2
        )
        var nextStyle = style()
        nextStyle.textMark = TextMarkStyle(kind: .underline, padding: .large, linePosition: .lower)

        if case .textMark(_, style: let updated) = mark.restyled(with: nextStyle, aspects: .textMark).shape {
            XCTAssertEqual(updated, TextMarkStyle(kind: .underline, padding: .large, linePosition: .high))
        } else {
            XCTFail("textMark のまま種類と余白のみ更新されるべき")
        }

        if case .textMark(_, style: let updated) = mark.restyled(with: nextStyle, aspects: .textMarkLinePosition).shape {
            XCTAssertEqual(updated, TextMarkStyle(kind: .highlight, padding: .small, linePosition: .lower))
        } else {
            XCTFail("textMark のまま行位置のみ更新されるべき")
        }

        if case .textMark(_, style: let updated) = mark.restyled(with: nextStyle, aspects: .all).shape {
            XCTAssertEqual(updated, nextStyle.textMark)
        } else {
            XCTFail("textMark のまま全スタイルが反映されるべき")
        }
    }

    func testWithFontSizeScalesRunsProportionally() {
        let text = Annotation(
            shape: .text(runs: [TextRun(text: "大", fontSize: 40), TextRun(text: "小", fontSize: 20)], origin: .zero, style: TextStyle()),
            color: .red,
            lineWidth: 0
        )
        guard case .text(let runs, _, _, _) = text.withFontSize(20).shape else { return XCTFail() }
        XCTAssertEqual(runs.map(\.fontSize), [20, 10])
        // 文字以外は変わらない
        XCTAssertEqual(arrow.withFontSize(30), arrow)
    }

    func testMultilineTextIsTallerAndKeepsLines() {
        let one = Annotation.textSize([TextRun(text: "メモ", fontSize: 20)])
        let two = Annotation.textSize([TextRun(text: "メモ\n2 行目", fontSize: 20)])
        XCTAssertGreaterThan(two.height, one.height * 1.8)
        XCTAssertEqual(Annotation.plainText([TextRun(text: "a\nb", fontSize: 20)]), "a\nb")
    }

    func testWrappedTextStaysWithinWidth() {
        let runs = [TextRun(text: "長い文字は、折り返す幅に届いたら下の行に回り込む", fontSize: 20)]
        let single = Annotation.textSize(runs)
        let wrapped = Annotation.textSize(runs, width: 100)
        XCTAssertLessThanOrEqual(wrapped.width, 100)
        XCTAssertGreaterThan(wrapped.height, single.height * 2)
        // 折り返す幅は、動かしても大きさを変えても保つ
        let text = Annotation(shape: .text(runs: runs, origin: .zero, style: TextStyle(), width: 100), color: .red, lineWidth: 0)
        guard case .text(_, _, _, let width) = text.translated(by: CGVector(dx: 3, dy: 3)).withFontSize(30).shape else { return XCTFail() }
        XCTAssertEqual(width, 100)
        XCTAssertLessThanOrEqual(text.bounds.width, 100)
    }

    func testFontFamilyFallsBackToSystemFont() {
        XCTAssertEqual(Annotation.textFont(size: 20, family: "存在しないフォント"), NSFont.boldSystemFont(ofSize: 20))
        let helvetica = Annotation.textFont(size: 20, family: "Helvetica")
        XCTAssertEqual(helvetica.familyName, "Helvetica")
        XCTAssertTrue(NSFontManager.shared.traits(of: helvetica).contains(.boldFontMask))
    }

    func testStylesWithoutFontFamilyStillDecode() throws {
        // フォントを選べるようになる前に保存したスタイルも読める
        let text = try JSONDecoder().decode(TextStyle.self, from: Data(#"{"decoration":"label","outline":0}"#.utf8))
        XCTAssertEqual(text.decoration, .label)
        XCTAssertNil(text.fontFamily)
        let counter = try JSONDecoder().decode(CounterStyle.self, from: Data(#"{"design":"plain","format":"number"}"#.utf8))
        XCTAssertNil(counter.fontFamily)
        var style = TextStyle()
        style.fontFamily = "Helvetica"
        XCTAssertEqual(try JSONDecoder().decode(TextStyle.self, from: JSONEncoder().encode(style)), style)
    }

    func testSnappedTo45KeepsLength() {
        let origin = CGPoint(x: 10, y: 10)
        // ほぼ右向きは、真横にそろう
        let right = CGPoint(x: 110, y: 18).snappedTo45(from: origin)
        XCTAssertEqual(right.y, 10, accuracy: 0.001)
        XCTAssertEqual(hypot(right.x - 10, right.y - 10), hypot(100, 8), accuracy: 0.001)
        // ほぼ斜めは、45° にそろう
        let diagonal = CGPoint(x: 60, y: 70).snappedTo45(from: origin)
        XCTAssertEqual(diagonal.x - 10, diagonal.y - 10, accuracy: 0.001)
    }

    func testTranslated() {
        let moved = arrow.translated(by: CGVector(dx: 5, dy: -3))
        guard case .arrow(let from, let to, _) = moved.shape else { return XCTFail() }
        XCTAssertEqual(from, CGPoint(x: 15, y: 7))
        XCTAssertEqual(to, CGPoint(x: 115, y: 7))
        XCTAssertEqual(moved.id, arrow.id)
    }

    func testArrowHitTest() {
        XCTAssertTrue(arrow.hitTest(CGPoint(x: 60, y: 12), tolerance: 3))
        XCTAssertFalse(arrow.hitTest(CGPoint(x: 60, y: 40), tolerance: 3))
    }

    func testCodableRoundTrip() throws {
        let annotations = [
            arrow,
            Annotation(shape: .counter(3, center: CGPoint(x: 5, y: 6), radius: 14, style: CounterStyle()), color: .green, lineWidth: 0),
            Annotation(shape: .text(runs: [TextRun(text: "メモ", fontSize: 24)], origin: CGPoint(x: 1, y: 2), style: TextStyle()), color: .black, lineWidth: 0),
        ]
        let data = try JSONEncoder().encode(annotations)
        XCTAssertEqual(try JSONDecoder().decode([Annotation].self, from: data), annotations)
    }

    func testFontSizesParseRejectsNaNAndHandlesUnits() {
        XCTAssertNil(FontSizes.parse("nan"))
        XCTAssertNil(FontSizes.parse("NaN"))
        XCTAssertNil(FontSizes.parse("inf"))
        XCTAssertNil(FontSizes.parse("-inf"))
        XCTAssertNil(FontSizes.parse("pt"))
        XCTAssertNil(FontSizes.parse(""))
        XCTAssertNil(FontSizes.parse("abc"))

        XCTAssertEqual(FontSizes.parse("24"), 24)
        XCTAssertEqual(FontSizes.parse("24 pt"), 24)
        XCTAssertEqual(FontSizes.parse("24PT"), 24)
        XCTAssertEqual(FontSizes.parse("２０.３"), 20.5)
        XCTAssertEqual(FontSizes.parse("300"), FontSizes.range.upperBound)
        XCTAssertEqual(FontSizes.parse("2"), FontSizes.range.lowerBound)
    }

    func testEmptyTextMarkBoundsIsZero() {
        let empty = Annotation(shape: .textMark([], style: TextMarkStyle()), color: .yellow, lineWidth: 4)
        XCTAssertEqual(empty.bounds, .zero)
    }

    func testTranslucentFillScalesWithAnnotationAlpha() {
        let base = TestImages.make(width: 80, height: 60) { _, _ in 255 }
        let shape = Annotation(
            shape: .rectangle(CGRect(x: 10, y: 10, width: 60, height: 40), style: ShapeStyle(corner: .none, fill: .translucent)),
            color: .red.withAlpha(0.2),
            lineWidth: 2
        )
        let rendered = ImageExporter.render(base: base, imageSize: CGSize(width: 80, height: 60), annotations: [shape], effects: EffectImages(), shadow: false)!
        let pixels = TestImages.pixels(of: rendered)
        let center = (30 * 80 + 40) * 4
        // 0.2 * 0.25 = 0.05 相当で薄く塗られる（25% 固定の 191 前後まで暗くならない）
        XCTAssertGreaterThan(pixels[center + 1], 230)
    }

    func testTextHighlightMarkerUsesMultiplyEvenWithShadow() {
        let base = TestImages.make(width: 120, height: 60) { _, _ in 200 }
        var style = TextStyle()
        style.marker = .highlight
        style.markerColor = .yellow
        let text = Annotation(
            shape: .text(runs: [TextRun(text: "     ", fontSize: 24)], origin: CGPoint(x: 10, y: 10), style: style),
            color: .black,
            lineWidth: 0
        )
        let withShadow = ImageExporter.render(base: base, imageSize: CGSize(width: 120, height: 60), annotations: [text], effects: EffectImages(), shadow: true)!
        let withoutShadow = ImageExporter.render(base: base, imageSize: CGSize(width: 120, height: 60), annotations: [text], effects: EffectImages(), shadow: false)!
        let pShadow = TestImages.pixels(of: withShadow)
        let pNoShadow = TestImages.pixels(of: withoutShadow)
        let sample = (22 * 120 + 24) * 4
        // 乗算合成なので背景の灰色が黄色く染まり（B < R）、影の有無で同じ色になる
        XCTAssertLessThan(pShadow[sample + 2], pShadow[sample])
        XCTAssertEqual(pShadow[sample], pNoShadow[sample])
        XCTAssertEqual(pShadow[sample + 1], pNoShadow[sample + 1])
        XCTAssertEqual(pShadow[sample + 2], pNoShadow[sample + 2])
    }
}

/// 矢印のスタイルの保存形式（前の版の形式も読める）
final class ArrowStyleCodingTests: XCTestCase {
    private func decode(_ json: String) throws -> ArrowStyle {
        try JSONDecoder().decode(ArrowStyle.self, from: Data(json.utf8))
    }

    func testLegacyKinds() throws {
        let double = try decode(#"{"head": 2, "kind": "double"}"#)
        XCTAssertEqual(double.head, .large)
        XCTAssertTrue(double.startHead)
        XCTAssertTrue(double.endHead)

        let none = try decode(#"{"kind": "none"}"#)
        XCTAssertFalse(none.hasHeads)

        let open = try decode(#"{"kind": "open"}"#)
        XCTAssertEqual(open.shape, .open)
        XCTAssertFalse(open.startHead)
        XCTAssertTrue(open.endHead)

        // 何もなければ、終点にだけ三角の矢じり
        let empty = try decode("{}")
        XCTAssertEqual(empty, ArrowStyle())
    }

    func testRoundTrip() throws {
        var style = ArrowStyle()
        style.head = .xlarge
        style.shape = .open
        style.startHead = true
        style.endHead = false
        let data = try JSONEncoder().encode(style)
        XCTAssertEqual(try JSONDecoder().decode(ArrowStyle.self, from: data), style)
    }
}

/// 編集つまみ（11 種類の書き込みそれぞれの範囲とつまみの形）
final class EditHandleTests: XCTestCase {
    private let baseColor = RGBAColor.red

    func testRectangularAnnotationsExposeEditableRectAndEightHandles() {
        let rect = CGRect(x: 10, y: 20, width: 80, height: 40)
        let targetRect = CGRect(x: 15, y: 25, width: 120, height: 60)
        let shapes: [Annotation.Shape] = [
            .rectangle(rect, style: ShapeStyle()),
            .ellipse(rect, style: ShapeStyle()),
            .mosaic(rect),
            .blur(rect),
            .spotlight(rect),
        ]
        for shape in shapes {
            let annotation = Annotation(shape: shape, color: baseColor, lineWidth: 3)
            XCTAssertEqual(annotation.editableRect, rect)
            XCTAssertEqual(annotation.editHandles.count, 8)
            let updated = annotation.withEditableRect(targetRect)
            XCTAssertEqual(updated.editableRect, targetRect)
        }
    }

    func testArrowExposesStartAndEndHandlesOnly() {
        let from = CGPoint(x: 10, y: 20)
        let to = CGPoint(x: 90, y: 70)
        let arrow = Annotation(shape: .arrow(from: from, to: to, style: ArrowStyle()), color: baseColor, lineWidth: 4)
        XCTAssertNil(arrow.editableRect)
        XCTAssertEqual(arrow.editHandles.count, 2)
        XCTAssertEqual(arrow.editHandles[0].0, .arrowStart)
        XCTAssertEqual(arrow.editHandles[0].1, from)
        XCTAssertEqual(arrow.editHandles[1].0, .arrowEnd)
        XCTAssertEqual(arrow.editHandles[1].1, to)
        XCTAssertEqual(arrow.withEditableRect(CGRect(x: 0, y: 0, width: 10, height: 10)), arrow)
    }

    func testNonRectangularAnnotationsHaveNoEditableRectOrHandles() {
        let freehand = [CGPoint(x: 0, y: 0), CGPoint(x: 20, y: 30)]
        let samples: [Annotation.Shape] = [
            .pen(freehand),
            .highlight(freehand),
            .text(runs: [TextRun(text: "A", fontSize: 20)], origin: .zero, style: TextStyle()),
            .counter(1, center: CGPoint(x: 20, y: 20), radius: 14, style: CounterStyle()),
            .textMark([], style: TextMarkStyle()),
        ]
        for shape in samples {
            let annotation = Annotation(shape: shape, color: baseColor, lineWidth: 4)
            XCTAssertNil(annotation.editableRect)
            XCTAssertTrue(annotation.editHandles.isEmpty)
            XCTAssertEqual(annotation.withEditableRect(CGRect(x: 0, y: 0, width: 50, height: 50)), annotation)
        }
    }
}
