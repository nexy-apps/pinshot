import XCTest

/// 不具合の報告・改善の依頼に自動で付ける情報
final class FeedbackContextTests: XCTestCase {
    typealias Setting = FeedbackContext.Setting
    typealias Row = FeedbackContext.Row

    /// 初期値のままの設定は送らない
    func testUnchangedSettingIsSkipped() {
        XCTAssertNil(Setting("画像：常に最前面に表示する", true, true).row)
    }

    /// 初期値から変えた設定は、初期値を添えて送る
    func testChangedSettingShowsInitial() {
        XCTAssertEqual(
            Setting("保存：保存方法", "決めたフォルダにすぐ保存", "毎回、保存先を聞く").row,
            Row(name: "保存：保存方法", value: "決めたフォルダにすぐ保存（初期値：毎回、保存先を聞く）")
        )
        XCTAssertEqual(Setting("画像：書き込みに影を付ける", false, true).row?.value, "オフ（初期値：オン）")
    }

    /// 並びは、いつも送るもの → 使っている様子 → 変えた設定の順（変えていない設定は入らない）
    func testOrder() {
        let rows = FeedbackContext.rows(
            always: [Row(name: "いつも", value: "まだ")],
            usage: [Row(name: "画面", value: "1 枚（2 倍）")],
            settings: [Setting("変えた設定", "B", "A"), Setting("変えていない設定", "A", "A")]
        )
        XCTAssertEqual(rows.map(\.name), ["いつも", "画面", "変えた設定"])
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
        XCTAssertEqual(FeedbackContext.shortcuts(changedCount: 2, unavailable: []), "初期設定から変更した 2 個")
        XCTAssertEqual(
            FeedbackContext.shortcuts(changedCount: 0, unavailable: ["範囲をキャプチャ", "録画"]),
            "初期設定のまま・使用できない 2 個（範囲をキャプチャ・録画）"
        )
    }
}

/// 画面の言葉（Pin シリーズの決まり 16 の節）。
/// テストには翻訳表を入れないので、画面の言葉はいつも元の言語の日本語（翻訳表のキー）で返る。日本語の文を確かめるテストは、これを前提にしている
final class InterfaceTextTests: XCTestCase {
    func testTestsSeeJapaneseText() {
        XCTAssertEqual(String(localized: RecordingLimit.twenty.label), "20 本")
        XCTAssertEqual(String(localized: HistoryPeriod.week.label), "1 週間")
    }

    func testReportUsesJapaneseWithValues() {
        // 報告には、引数を埋めた日本語を送る
        XCTAssertEqual(HistoryLimit.hundred.label.japanese, "100 件")
        XCTAssertEqual(RecordingSizeLimit.five.label.japanese, "5 GB まで")
    }
}
