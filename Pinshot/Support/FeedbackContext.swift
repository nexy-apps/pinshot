import Foundation

/// 不具合の報告・改善の依頼に自動で付ける情報（名前と値の 1 行）を組み立てる決まり。どちらの種類でも同じものを付ける（部品 0.1.2 から）。
///
/// 決まりは共通のノート「不具合・改善の依頼の窓口（仕様）」の 15 の節「Pinshot で自動で付ける情報」。
/// - いつも送るもの（許可・範囲を選ぶ画面）と使っている様子（画面の数など）は、値をそのまま送る
/// - ほかの設定は、初期値から変えたものだけを、「くわしく（初期値：シンプル）」のように初期値を添えて送る
///
/// 名前は設定の画面と同じ言葉で「タブの名前：項目の名前」と書く（値も画面に出ている言葉にする）。
/// 個人の情報になりうるもの（フォルダの場所・アカウント名・画像や文字の中身・ウィンドウの名前）は、ここに渡さない
enum FeedbackContext {
    /// 送る 1 行
    struct Row: Equatable {
        var name: String
        var value: String
    }

    /// 初期値から変えたときだけ送る設定の 1 つ
    struct Setting {
        /// 「タブの名前：項目の名前」
        var name: String
        /// いまの値（画面に出ている言葉）
        var value: String
        /// 初期値（画面に出ている言葉）
        var initial: String

        init(_ name: String, _ value: String, _ initial: String) {
            self.name = name
            self.value = value
            self.initial = initial
        }

        /// オン・オフの設定
        init(_ name: String, _ value: Bool, _ initial: Bool) {
            self.init(name, FeedbackContext.onOff(value), FeedbackContext.onOff(initial))
        }

        /// 送る 1 行。初期値のままなら nil
        var row: Row? {
            value == initial ? nil : Row(name: name, value: "\(value)（初期値：\(initial)）")
        }
    }

    /// 送る行の並びを作る。並びは「いつも送るもの → 使っている様子 → 変えた設定」の順。
    /// 部品は全体で 20 行（部品が集める 3 行を除くと 17 行）までしか送らない（超えた分は後ろから切る）ので、大事なものを前に置く
    static func rows(always: [Row], usage: [Row], settings: [Setting]) -> [Row] {
        always + usage + settings.compactMap(\.row)
    }

    /// オン・オフの設定の値の言葉
    static func onOff(_ isOn: Bool) -> String {
        isOn ? "オン" : "オフ"
    }

    /// 画面の数と倍率の言葉（例：「2 枚（2 倍・1 倍）」）。倍率は画面の並びの順
    static func screens(scales: [Double]) -> String {
        guard !scales.isEmpty else { return "0 枚" }
        let words = scales.map { scale in
            // 2.0 は「2」、1.5 のような倍率はそのまま
            scale == scale.rounded() ? "\(Int(scale)) 倍" : "\(scale) 倍"
        }
        return "\(scales.count) 枚（\(words.joined(separator: "・"))）"
    }

    /// ショートカットの様子の言葉。
    /// - Parameters:
    ///   - changedCount: 初期設定から変えた操作の数（外したものも含む）
    ///   - unavailable: ほかのアプリが同じキーを使っていて効かない操作の名前（アプリの言葉）
    static func shortcuts(changedCount: Int, unavailable: [String]) -> String {
        let changed = changedCount == 0 ? "初期設定のまま" : "初期設定から変えた \(changedCount) 個"
        guard !unavailable.isEmpty else { return changed }
        return "\(changed)・効かない \(unavailable.count) 個（\(unavailable.joined(separator: "・"))）"
    }
}

extension LocalizedStringResource {
    /// 訳す前の日本語（引数を埋めたもの）。不具合・改善の依頼の報告に使う（報告の中身は、画面の言語によらず日本語のまま。
    /// Pin シリーズの決まり 16 の節）。翻訳表の元の言語が日本語なので、日本語を指定して引くと、キーの日本語がそのまま返る
    var japanese: String {
        var resource = self
        resource.locale = Locale(identifier: "ja")
        return String(localized: resource)
    }
}
