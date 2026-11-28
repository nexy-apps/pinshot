import XCTest

/// 不具合の報告に自動で付ける情報
final class FeedbackContextTests: XCTestCase {
    typealias Setting = FeedbackContext.Setting
    typealias Row = FeedbackContext.Row

    /// いつも送る設定は、初期値のままでも値をそのまま送る
    func testAlwaysSettingIsSentAsIs() {
        let rows = FeedbackContext.rows(
            settings: [Setting(name: "一般：範囲を選ぶ画面", value: "シンプル", initial: "シンプル", always: true)],
            usage: []
        )
        XCTAssertEqual(rows, [Row(name: "一般：範囲を選ぶ画面", value: "シンプル")])
    }

    /// ほかの設定は、初期値のままなら送らない
    func testUnchangedSettingIsSkipped() {
        let rows = FeedbackContext.rows(
            settings: [Setting(name: "画像：常に最前面に表示する", value: "オン", initial: "オン")],
            usage: []
        )
        XCTAssertEqual(rows, [])
    }

    /// 初期値から変えた設定は、初期値を添えて送る
    func testChangedSettingShowsInitial() {
        let rows = FeedbackContext.rows(
            settings: [Setting(name: "保存：保存の仕方", value: "決めたフォルダにすぐ保存", initial: "毎回、保存先を聞く")],
            usage: []
        )
        XCTAssertEqual(rows, [Row(name: "保存：保存の仕方", value: "決めたフォルダにすぐ保存（初期値：毎回、保存先を聞く）")])
    }

    /// 並びは、いつも送る設定 → 使っている様子 → 変えた設定の順
    func testOrder() {
        let rows = FeedbackContext.rows(
            settings: [
                Setting(name: "変えた設定", value: "B", initial: "A"),
                Setting(name: "いつもの設定", value: "まだ", initial: "許可済み", always: true),
                Setting(name: "変えていない設定", value: "A", initial: "A"),
            ],
            usage: [Row(name: "画面", value: "1 枚（2 倍）")]
        )
        XCTAssertEqual(rows.map(\.name), ["いつもの設定", "画面", "変えた設定"])
        // いつも送る設定は、初期値と違っても初期値を添えない
        XCTAssertEqual(rows.first?.value, "まだ")
    }

    /// 値の言葉
    func testValueWords() {
        XCTAssertEqual(FeedbackContext.onOff(true), "オン")
        XCTAssertEqual(FeedbackContext.onOff(false), "オフ")
        XCTAssertEqual(FeedbackContext.permission(true), "許可済み")
        XCTAssertEqual(FeedbackContext.permission(false), "まだ")
        XCTAssertEqual(FeedbackContext.count(3, unit: "枚"), "3 枚")
    }

    /// 画面の数と倍率
    func testScreens() {
        XCTAssertEqual(FeedbackContext.screens(scales: [2, 1]), "2 枚（2 倍・1 倍）")
        XCTAssertEqual(FeedbackContext.screens(scales: [1.5]), "1 枚（1.5 倍）")
        XCTAssertEqual(FeedbackContext.screens(scales: []), "0 枚")
    }

    /// ショートカットの様子
    func testShortcuts() {
        XCTAssertEqual(FeedbackContext.shortcuts(changedCount: 0, unavailable: []), "初期設定のまま")
        XCTAssertEqual(FeedbackContext.shortcuts(changedCount: 2, unavailable: []), "初期設定から変えた 2 個")
        XCTAssertEqual(
            FeedbackContext.shortcuts(changedCount: 0, unavailable: ["範囲をキャプチャ", "録画"]),
            "初期設定のまま・効かない 2 個（範囲をキャプチャ・録画）"
        )
    }
}
