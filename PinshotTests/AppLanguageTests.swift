import XCTest

/// 画面の言語の設定と、画面に出す言語の決め方（Pin シリーズの決まり 16 の節）
final class AppLanguageTests: XCTestCase {
    /// テストごとに別の設定の置き場所を作り、終わったら消す
    private func withSetting(_ body: (AppLanguageSetting, UserDefaults, String) -> Void) {
        let suite = "app.nexy.Pinshot.tests.language.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        body(AppLanguageSetting(defaults: defaults, domain: suite), defaults, suite)
    }

    /// 初めは自動（アプリの設定に何も書いていない）
    func testDefaultIsAutomatic() {
        withSetting { setting, _, _ in
            XCTAssertEqual(setting.value, .automatic)
        }
    }

    /// 日本語・English を選ぶと AppleLanguages に書き、自動にすると消す
    func testStore() {
        withSetting { setting, defaults, suite in
            setting.value = .english
            XCTAssertEqual(defaults.persistentDomain(forName: suite)?[AppLanguageSetting.key] as? [String], ["en"])
            XCTAssertEqual(setting.value, .english)

            setting.value = .japanese
            XCTAssertEqual(setting.value, .japanese)

            setting.value = .automatic
            XCTAssertNil(defaults.persistentDomain(forName: suite)?[AppLanguageSetting.key])
            XCTAssertEqual(setting.value, .automatic)
        }
    }

    /// システム設定でアプリごとに選んだ言語（「en-US」など）も読める。ほかの言語は自動の扱い
    func testReadsSystemSettingsValues() {
        XCTAssertEqual(AppLanguage(appleLanguages: ["en-US"]), .english)
        XCTAssertEqual(AppLanguage(appleLanguages: ["ja-JP", "en-US"]), .japanese)
        XCTAssertEqual(AppLanguage(appleLanguages: ["en_GB"]), .english)
        XCTAssertEqual(AppLanguage(appleLanguages: ["fr-FR"]), .automatic)
        XCTAssertEqual(AppLanguage(appleLanguages: []), .automatic)
        XCTAssertEqual(AppLanguage(appleLanguages: nil), .automatic)
    }

    /// 自動: Mac のいちばん上の言語が日本語なら日本語、ほかは英語（2 番目より下は見ない）
    func testAutomaticInterfaceLanguage() {
        XCTAssertEqual(AppLanguage.automatic.interfaceLanguage(systemLanguages: ["ja-JP"]), "ja")
        XCTAssertEqual(AppLanguage.automatic.interfaceLanguage(systemLanguages: ["ja-JP", "en-US"]), "ja")
        XCTAssertEqual(AppLanguage.automatic.interfaceLanguage(systemLanguages: ["en-US"]), "en")
        XCTAssertEqual(AppLanguage.automatic.interfaceLanguage(systemLanguages: ["en-JP", "ja-JP"]), "en")
        XCTAssertEqual(AppLanguage.automatic.interfaceLanguage(systemLanguages: ["fr-FR"]), "en")
        XCTAssertEqual(AppLanguage.automatic.interfaceLanguage(systemLanguages: ["zh-Hans-CN"]), "en")
        XCTAssertEqual(AppLanguage.automatic.interfaceLanguage(systemLanguages: ["de-DE", "ja-JP"]), "en")
        XCTAssertEqual(AppLanguage.automatic.interfaceLanguage(systemLanguages: []), "en")
    }

    /// 日本語・English を選んでいれば、Mac の言語によらずその言語
    func testChosenInterfaceLanguage() {
        XCTAssertEqual(AppLanguage.japanese.interfaceLanguage(systemLanguages: ["en-US"]), "ja")
        XCTAssertEqual(AppLanguage.english.interfaceLanguage(systemLanguages: ["ja-JP"]), "en")
    }
}
