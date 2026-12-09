import AppKit
import Carbon.HIToolbox
import XCTest

/// 端のドラッグで大きさを変える計算
final class ResizeEdgesTests: XCTestCase {
    private let bounds = NSRect(x: 0, y: 0, width: 200, height: 100)

    func testEdgesAtPoint() {
        // flipped（左上が原点）のビューでは、y の小さい方が上
        XCTAssertEqual(ResizeEdges.at(NSPoint(x: 2, y: 2), in: bounds, zone: 8, flipped: true), [.left, .top])
        XCTAssertEqual(ResizeEdges.at(NSPoint(x: 2, y: 2), in: bounds, zone: 8, flipped: false), [.left, .bottom])
        XCTAssertEqual(ResizeEdges.at(NSPoint(x: 199, y: 50), in: bounds, zone: 8, flipped: true), [.right])
        XCTAssertEqual(ResizeEdges.at(NSPoint(x: 100, y: 50), in: bounds, zone: 8, flipped: true), [])
    }

    func testDraggingRightEdgeKeepsLeftEdge() {
        let target = ResizeEdges.right.resizeTarget(startFrame: bounds, dx: 50, dy: 0)
        XCTAssertEqual(target.width, 250)
        XCTAssertEqual(target.anchor, NSPoint(x: 0, y: 50))
    }

    func testDraggingBottomEdgeUsesAspectRatio() {
        // 下の端を 20 下げる（スクリーン座標は上が +）→ 高さ 120、幅は縦横比で 240
        let target = ResizeEdges.bottom.resizeTarget(startFrame: bounds, dx: 0, dy: -20)
        XCTAssertEqual(target.width, 240, accuracy: 0.001)
        XCTAssertEqual(target.anchor, NSPoint(x: 100, y: 100))
    }

    func testCornerFollowsTheLargerChange() {
        let target = ResizeEdges([.top, .right]).resizeTarget(startFrame: bounds, dx: 10, dy: 30)
        // 幅は 5% 、高さは 30% 大きくしたので、高さに合わせる
        XCTAssertEqual(target.width, 260, accuracy: 0.001)
        XCTAssertEqual(target.anchor, NSPoint(x: 0, y: 0))
    }

    func testZeroSizedFrameDoesNotProduceNaN() {
        let zeroFrame = NSRect(x: 10, y: 20, width: 0, height: 0)
        let target = ResizeEdges([.top, .right]).resizeTarget(startFrame: zeroFrame, dx: 15, dy: 25)
        XCTAssertTrue(target.width.isFinite)
        XCTAssertTrue(target.anchor.x.isFinite)
        XCTAssertTrue(target.anchor.y.isFinite)
    }
}

/// ショートカット
final class ShortcutTests: XCTestCase {
    func testDisplayStringOrder() {
        let shortcut = Shortcut(keyCode: UInt32(kVK_ANSI_2), modifiers: UInt32(cmdKey | shiftKey | optionKey | controlKey), key: "2")
        XCTAssertEqual(shortcut.displayString, "⌃⌥⇧⌘2")
        XCTAssertEqual(Shortcut.default.displayString, "⇧⌘2")
    }

    func testCodableRoundTrip() throws {
        let data = try JSONEncoder().encode(Shortcut.default)
        XCTAssertEqual(try JSONDecoder().decode(Shortcut.self, from: data), .default)
    }

    func testModifierConversions() {
        let flags: NSEvent.ModifierFlags = [.command, .shift]
        XCTAssertEqual(Shortcut.carbonModifiers(from: flags), UInt32(cmdKey | shiftKey))
        XCTAssertEqual(Shortcut.default.menuModifierMask, flags)
        XCTAssertEqual(Shortcut.carbonModifiers(from: []), 0)
    }

    func testMenuGroupsCoverEveryActionOnce() {
        let grouped = ShortcutAction.captureActions + ShortcutAction.recordActions + ShortcutAction.pinActions + ShortcutAction.historyActions
        XCTAssertEqual(Set(grouped), Set(ShortcutAction.allCases))
        XCTAssertEqual(grouped.count, ShortcutAction.allCases.count)
    }

    func testMenuKeyEquivalent() {
        func shortcut(_ keyCode: Int, _ key: String = "") -> Shortcut {
            Shortcut(keyCode: UInt32(keyCode), modifiers: UInt32(cmdKey), key: key)
        }
        XCTAssertEqual(shortcut(kVK_Space, "Space").menuKeyEquivalent, " ")
        XCTAssertEqual(shortcut(kVK_Return, "↩").menuKeyEquivalent, "\r")
        XCTAssertEqual(shortcut(kVK_Tab, "⇥").menuKeyEquivalent, "\t")
        XCTAssertEqual(shortcut(kVK_Delete, "⌫").menuKeyEquivalent, "\u{08}")
        XCTAssertEqual(shortcut(kVK_ForwardDelete, "⌦").menuKeyEquivalent, String(UnicodeScalar(NSDeleteFunctionKey)!))
        XCTAssertEqual(shortcut(kVK_Escape, "⎋").menuKeyEquivalent, "\u{1b}")
        XCTAssertEqual(shortcut(kVK_LeftArrow, "←").menuKeyEquivalent, String(UnicodeScalar(NSLeftArrowFunctionKey)!))
        XCTAssertEqual(shortcut(kVK_RightArrow, "→").menuKeyEquivalent, String(UnicodeScalar(NSRightArrowFunctionKey)!))
        XCTAssertEqual(shortcut(kVK_DownArrow, "↓").menuKeyEquivalent, String(UnicodeScalar(NSDownArrowFunctionKey)!))
        XCTAssertEqual(shortcut(kVK_UpArrow, "↑").menuKeyEquivalent, String(UnicodeScalar(NSUpArrowFunctionKey)!))
        XCTAssertEqual(shortcut(kVK_F1, "F1").menuKeyEquivalent, String(UnicodeScalar(NSF1FunctionKey)!))
        XCTAssertEqual(shortcut(kVK_F12, "F12").menuKeyEquivalent, String(UnicodeScalar(NSF12FunctionKey)!))
        XCTAssertEqual(shortcut(kVK_ANSI_A, "A").menuKeyEquivalent, "a")
    }
}

/// 書き出し
final class ImageExporterTests: XCTestCase {
    func testDecorateAddsPaddingAtImageScale() {
        // 2 倍（Retina）の画像：100×50 ポイント = 200×100 ピクセル
        let image = TestImages.make(width: 200, height: 100) { _, _ in 128 }
        var decoration = ExportDecoration()
        decoration.isEnabled = true
        decoration.padding = .small // 24pt
        let output = ImageExporter.decorate(image, pointSize: CGSize(width: 100, height: 50), with: decoration)
        XCTAssertEqual(output?.image.width, 200 + 24 * 2 * 2)
        XCTAssertEqual(output?.image.height, 100 + 24 * 2 * 2)
        XCTAssertEqual(output?.pointSize, CGSize(width: 148, height: 98))
    }

    func testRenderCropsToTheCropRect() {
        let image = TestImages.make(width: 200, height: 100) { _, _ in 128 }
        let rendered = ImageExporter.render(
            base: image,
            imageSize: CGSize(width: 100, height: 50),
            annotations: [],
            effects: EffectImages(),
            crop: CGRect(x: 10, y: 5, width: 40, height: 20)
        )
        XCTAssertEqual(rendered?.width, 80)
        XCTAssertEqual(rendered?.height, 40)
    }

    func testUniqueURLDoesNotOverwrite() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("PinshotTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let first = ImageExporter.uniqueURL(in: folder, fileName: "Pinshot.png")
        XCTAssertEqual(first.lastPathComponent, "Pinshot.png")
        try Data([1]).write(to: first)

        let second = ImageExporter.uniqueURL(in: folder, fileName: "Pinshot.png")
        XCTAssertEqual(second.lastPathComponent, "Pinshot 2.png")
        try Data([2]).write(to: second)

        XCTAssertEqual(ImageExporter.uniqueURL(in: folder, fileName: "Pinshot.png").lastPathComponent, "Pinshot 3.png")
    }

    func testZeroImageSizeReturnsNil() {
        let image = TestImages.make(width: 20, height: 20) { _, _ in 128 }
        XCTAssertNil(ImageExporter.render(base: image, imageSize: .zero, annotations: [], effects: EffectImages()))
        XCTAssertNil(ImageExporter.render(base: image, imageSize: CGSize(width: 20, height: 0), annotations: [], effects: EffectImages()))
    }

    func testRenderWithoutAnnotationsPreservesPixels() throws {
        let image = TestImages.make(width: 20, height: 10) { x, _ in x < 10 ? 40 : 210 }
        let uncropped = try XCTUnwrap(
            ImageExporter.render(base: image, imageSize: CGSize(width: 20, height: 10), annotations: [], effects: EffectImages())
        )
        XCTAssertEqual(TestImages.pixels(of: uncropped)[0], 40)

        let cropped = try XCTUnwrap(
            ImageExporter.render(
                base: image,
                imageSize: CGSize(width: 20, height: 10),
                annotations: [],
                effects: EffectImages(),
                crop: CGRect(x: 10, y: 0, width: 10, height: 10)
            )
        )
        XCTAssertEqual(cropped.width, 10)
        XCTAssertEqual(TestImages.pixels(of: cropped)[0], 210)
    }
}

/// 画像のファイルを読む
final class ImageLoadingTests: XCTestCase {
    /// 読んだあとにファイルを消しても、画像は空にならない（文字の履歴から浮かせた画像を、もう一度読み取ると、
    /// 同じ文字の履歴をまとめるときに元のファイルを消すため、浮かせた画像が見えなくなっていた）
    func testLoadedImageSurvivesFileDeletion() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).png")
        let original = TestImages.make(width: 8, height: 8) { _, _ in 200 }
        let png = try XCTUnwrap(ImageExporter.pngData(original, pointSize: CGSize(width: 8, height: 8)))
        try png.write(to: url)
        let loaded = try XCTUnwrap(CGImage.load(contentsOf: url))
        try FileManager.default.removeItem(at: url)
        let pixels = TestImages.pixels(of: loaded)
        XCTAssertEqual(pixels.first, 200, "ファイルを消したあとも、読んだ画像を描ける")
        XCTAssertEqual(pixels[3], 255, "透明になっていない")
    }
}

/// ツールのまとめ方（ツールバーのボタン）とキー。ツールを足したときの足し忘れに気づけるようにする
final class ToolGroupTests: XCTestCase {
    /// どのツールも、ちょうど 1 つの組のボタンに入る（入れ忘れると、ツールバーにボタンが出ない）
    func testEveryToolIsInExactlyOneGroup() {
        for tool in Tool.allCases {
            let groups = ToolGroup.allCases.filter { $0.tools.contains(tool) }
            XCTAssertEqual(groups, [ToolGroup.group(of: tool)], "\(tool) の組")
        }
    }

    /// ツールのキーは重ならない（重なると、先に見つけたツールしか選べない）。色の 1〜6 と太さの [ ] とも重ならない
    func testToolShortcutsAreUnique() {
        let keys = Tool.allCases.map(\.shortcut)
        XCTAssertEqual(Set(keys).count, keys.count)
        for reserved in ["1", "2", "3", "4", "5", "6", "[", "]"] {
            XCTAssertFalse(keys.contains(reserved), reserved)
        }
    }
}

/// 範囲を選ぶ画面で選んでいるもの（モード・タイマー・録画でウィンドウだけを選ぶか）
@MainActor
final class CaptureOptionsTests: XCTestCase {
    func testTimerCycles() {
        let options = CaptureOptions(mode: .region, timer: 0)
        let seen = (0..<4).map { _ in
            options.cycleTimer()
            return options.timer
        }
        XCTAssertEqual(seen, [3, 5, 10, 0])
    }

    /// space は範囲 ⇄ ウィンドウ。録画のときは切り替えない（クリックでウィンドウを選べるため）
    func testSpaceTogglesRegionAndWindowExceptRecording() {
        let options = CaptureOptions(mode: .region, timer: 0)
        options.toggleRegionAndWindow()
        XCTAssertEqual(options.mode, .window)
        options.toggleRegionAndWindow()
        XCTAssertEqual(options.mode, .region)

        options.mode = .record
        XCTAssertFalse(options.togglesWithSpace)
        options.toggleRegionAndWindow()
        XCTAssertEqual(options.mode, .record)
    }

    /// 「ウィンドウを録画」：ドラッグで範囲を選ばず、案内も変える。ほかのモードに変えたら、ふつうの録画に戻る
    func testRecordWindowOnly() {
        let options = CaptureOptions(mode: .record, timer: 0, recordsWindowOnly: true)
        XCTAssertTrue(options.recordsWindowOnly)
        XCTAssertFalse(options.selectsRegion)
        XCTAssertEqual(options.hint, "録画したいウィンドウをクリック")

        options.mode = .region
        XCTAssertFalse(options.recordsWindowOnly)
        options.mode = .record
        XCTAssertTrue(options.selectsRegion, "ほかのモードを通ったら、ドラッグで範囲も選べる録画")
        XCTAssertEqual(options.hint, CaptureMode.record.hint)
    }

    /// 録画のモードでなければ、ウィンドウだけを選ぶ録画にはしない
    func testWindowOnlyIsIgnoredOutsideRecording() {
        let options = CaptureOptions(mode: .region, timer: 0, recordsWindowOnly: true)
        XCTAssertFalse(options.recordsWindowOnly)
        XCTAssertTrue(options.selectsRegion)
    }
}

/// 割合（%）の表記
final class PercentTextTests: XCTestCase {
    func testPercentText() {
        XCTAssertEqual(0.8.percentText, "80%")
        XCTAssertEqual(CGFloat(1.5).percentText, "150%")
        XCTAssertEqual(0.666.percentText, "67%")
    }
}

/// 保存したものを置く場所（保存先の中を、種類ごと・月ごとに分ける）
final class SaveLocationTests: XCTestCase {
    private let base = URL(fileURLWithPath: "/Users/me/Desktop", isDirectory: true)
    private var date: Date {
        Calendar.tokyo.date(from: DateComponents(year: 2026, month: 3, day: 9, hour: 12))!
    }

    func testNotSeparatedUsesBase() {
        // 初期設定は分けない（保存先にそのまま置く）
        for kind in ExportKind.allCases {
            XCTAssertEqual(SaveLocation.folder(base: base, kind: kind, byKind: false, byMonth: false, date: date, calendar: .tokyo).path, "/Users/me/Desktop")
        }
    }

    func testSeparatedByKind() {
        let paths = ExportKind.allCases.map { SaveLocation.folder(base: base, kind: $0, byKind: true, byMonth: false, date: date, calendar: .tokyo).path }
        XCTAssertEqual(paths, ["/Users/me/Desktop/Images", "/Users/me/Desktop/GIF", "/Users/me/Desktop/Videos"])
    }

    func testSeparatedByKindAndMonth() {
        // 種類の中を、月ごとに分ける（月は 2 けた。並べたとき古い順）
        XCTAssertEqual(SaveLocation.folder(base: base, kind: .movie, byKind: true, byMonth: true, date: date, calendar: .tokyo).path, "/Users/me/Desktop/Videos/2026-03")
        XCTAssertEqual(SaveLocation.folder(base: base, kind: .image, byKind: false, byMonth: true, date: date, calendar: .tokyo).path, "/Users/me/Desktop/2026-03")
    }
}
