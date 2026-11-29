import Foundation

// 画面の言葉を、決めた言語で引く（Pin シリーズの決まり 16 の節）。
// ふだんの画面の言葉は、起動したときに決めた言語で引く（String(localized:)・Text など）。
// ここは、それとは別の言語で引きたいときに使う

extension LocalizedStringResource {
    /// 決めた言語（「ja」か「en」）で引いた言葉（引数を埋めたもの）。いまの画面の言語によらない。
    /// 言語を選んだあとの「開き直す」の案内を、選んだ言語で出すときに使う
    func localized(in language: String) -> String {
        var resource = self
        resource.locale = Locale(identifier: language)
        return String(localized: resource)
    }

    /// 訳す前の日本語（引数を埋めたもの）。不具合・改善の依頼の報告に使う（報告の中身は、画面の言語によらず日本語のまま）。
    /// 翻訳表の元の言語が日本語なので、日本語を指定して引くと、キーの日本語がそのまま返る
    var japanese: String {
        localized(in: "ja")
    }
}
