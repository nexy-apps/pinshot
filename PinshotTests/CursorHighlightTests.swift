import XCTest

/// 録画のカーソルの強調（選択肢と、円・波紋を出す決まり）
final class CursorHighlightTests: XCTestCase {
    private let area = CGRect(x: 100, y: 100, width: 200, height: 100)
    private let inside = CGPoint(x: 150, y: 150)

    private func tracker(_ typing: TypingCircleMode = .always, first: CursorSample) -> CursorHighlightTracker {
        CursorHighlightTracker(area: area, typing: typing, first: first)
    }

    /// 選択肢（この順に並べる。設定に残す値は変えない）と大きさ
    func testChoices() {
        XCTAssertEqual(CursorHighlightColor.allCases.map(\.rawValue), ["yellow", "red", "green", "blue"])
        XCTAssertEqual(CursorHighlightColor.allCases.map(\.rgba), [.yellow, .red, .green, .blue])
        XCTAssertEqual(CursorHighlightSize.allCases.map(\.rawValue), ["small", "medium", "large"])
        XCTAssertEqual(CursorHighlightSize.allCases.map(\.diameter), [24, 38, 52])
        XCTAssertEqual(TypingCircleMode.allCases.map(\.rawValue), ["always", "hidden"])
    }

    /// 初期設定（オフ・青・小・常に表示）
    func testDefaults() {
        XCTAssertFalse(CursorHighlightDefaults.isOn)
        XCTAssertEqual(CursorHighlightDefaults.color, .blue)
        XCTAssertEqual(CursorHighlightDefaults.size, .small)
        XCTAssertEqual(CursorHighlightDefaults.typing, .always)
    }

    /// 始める前のクリックでは、波紋を出さない
    func testClicksBeforeStartAreIgnored() {
        let first = CursorSample(location: inside, leftClicks: 500, rightClicks: 30)
        var tracker = tracker(first: first)
        XCTAssertEqual(tracker.update(first), .init(circle: inside, ripple: nil))
    }

    /// 左でも右でも、回数が変わったら 1 つ出す（回数が一周しても出す）
    func testRippleOnLeftAndRightClick() {
        var sample = CursorSample(location: inside, leftClicks: .max, rightClicks: 3)
        var tracker = tracker(first: sample)
        sample.leftClicks = 0
        XCTAssertEqual(tracker.update(sample).ripple, inside)
        XCTAssertNil(tracker.update(sample).ripple)
        sample.rightClicks = 4
        XCTAssertEqual(tracker.update(sample).ripple, inside)
        XCTAssertNil(tracker.update(sample).ripple)
    }

    /// 操作パネルの上のクリックでは、波紋を出さない（円は出す）
    func testNoRippleOverPanel() {
        var sample = CursorSample(location: inside)
        var tracker = tracker(first: sample)
        sample.leftClicks = 1
        let panel = CGRect(x: 140, y: 140, width: 40, height: 20)
        XCTAssertEqual(tracker.update(sample, excluding: panel), .init(circle: inside, ripple: nil))
    }

    /// 範囲の外では、円も波紋も出さない。範囲の上の端は中に数える
    func testOutsideAndTopEdge() {
        var sample = CursorSample(location: inside)
        var tracker = tracker(first: sample)
        sample.location = CGPoint(x: 99, y: 150)
        sample.leftClicks = 1
        XCTAssertEqual(tracker.update(sample), .init(circle: nil, ripple: nil))
        sample.location = CGPoint(x: 150, y: 200)
        XCTAssertEqual(tracker.update(sample).circle, sample.location)
    }

    /// 「隠す」：文字を打つと円を隠し、マウスを動かすかクリックすると戻す
    func testTypingHidesCircleUntilMouseIsUsed() {
        var sample = CursorSample(location: inside)
        var tracker = tracker(.hidden, first: sample)
        sample.keyDowns = 1
        XCTAssertNil(tracker.update(sample).circle)
        XCTAssertNil(tracker.update(sample).circle)
        sample.location.x += 1
        XCTAssertEqual(tracker.update(sample).circle, sample.location)
        sample.keyDowns = 2
        XCTAssertNil(tracker.update(sample).circle)
        sample.leftClicks = 1
        XCTAssertEqual(tracker.update(sample), .init(circle: sample.location, ripple: sample.location))
    }

    /// ⌘・⌃ を押しながらのキーでは隠さない。「常に表示」では、何を打っても隠さない
    func testShortcutsAndAlwaysKeepCircle() {
        var sample = CursorSample(location: inside)
        var hidden = tracker(.hidden, first: sample)
        var always = tracker(.always, first: sample)
        sample.keyDowns = 1
        XCTAssertEqual(always.update(sample).circle, inside)
        sample.hasCommandOrControl = true
        XCTAssertEqual(hidden.update(sample).circle, inside)
        // ⌘ を離しただけでは隠さない
        sample.hasCommandOrControl = false
        XCTAssertEqual(hidden.update(sample).circle, inside)
    }
}
