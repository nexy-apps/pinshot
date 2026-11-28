import Foundation

/// 不具合の報告に自動で付ける情報（名前と値の 1 行）を組み立てる決まり。
///
/// 決まりは共通のノート「不具合・改善の依頼の窓口（仕様）」の 15 の節「Pinshot で自動で付ける情報」。
/// - いつも送る設定（許可・範囲を選ぶ画面）は、値をそのまま送る
/// - ほかの設定は、初期値から変えたものだけを、「くわしく（初期値：シンプル）」のように初期値を添えて送る
/// - 使っている様子（画面の数など）は、いつも送る
///
/// 名前は設定の画面と同じ言葉で「タブの名前：項目の名前」と書く（値も画面に出ている言葉にする）。
/// 個人の情報になりうるもの（フォルダの場所・アカウント名・画像や文字の中身・ウィンドウの名前）は、ここに渡さない
enum FeedbackContext {
    /// 送る 1 行
    struct Row: Equatable {
        var name: String
        var value: String
    }

    /// 設定の 1 つ
    struct Setting: Equatable {
        /// 「タブの名前：項目の名前」
        var name: String
        /// いまの値（画面に出ている言葉）
        var value: String
        /// 初期値（画面に出ている言葉）
        var initial: String
        /// 初期値のままでも送るか
        var always: Bool

        init(name: String, value: String, initial: String, always: Bool = false) {
            self.name = name
            self.value = value
            self.initial = initial
            self.always = always
        }

        /// 送る 1 行。送らないときは nil
        var row: Row? {
            if always { return Row(name: name, value: value) }
            guard value != initial else { return nil }
            return Row(name: name, value: "\(value)（初期値：\(initial)）")
        }
    }

    /// 送る行の並びを作る。並びは「いつも送る設定 → 使っている様子 → 変えた設定」の順。
    /// 部品は全体で 20 行（部品が集める 3 行を除くと 17 行）までしか送らない（超えた分は後ろから切る）ので、大事なものを前に置く
    static func rows(settings: [Setting], usage: [Row]) -> [Row] {
        let always = settings.filter(\.always).compactMap(\.row)
        let changed = settings.filter { !$0.always }.compactMap(\.row)
        return always + usage + changed
    }

    /// オン・オフの設定の値の言葉
    static func onOff(_ isOn: Bool) -> String {
        isOn ? "オン" : "オフ"
    }

    /// 許可の値の言葉（設定の画面の「許可済み」に合わせる）
    static func permission(_ isGranted: Bool) -> String {
        isGranted ? "許可済み" : "まだ"
    }

    /// 数の値の言葉（例：「3 枚」）
    static func count(_ value: Int, unit: String) -> String {
        "\(value) \(unit)"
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
        var parts: [String] = []
        parts.append(changedCount == 0 ? "初期設定のまま" : "初期設定から変えた \(changedCount) 個")
        if !unavailable.isEmpty {
            parts.append("効かない \(unavailable.count) 個（\(unavailable.joined(separator: "・"))）")
        }
        return parts.joined(separator: "・")
    }
}
