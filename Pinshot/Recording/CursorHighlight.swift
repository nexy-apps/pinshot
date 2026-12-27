import CoreGraphics
import Foundation

// 録画でカーソルを強調する（カーソルの下の円と、クリックの波紋）ときの決まり。
// 画面に関係ない部分だけを置く（テストで確かめる）。描くのは CursorHighlightOverlay

/// 円と波紋の色（この順に並べる）
enum CursorHighlightColor: String, CaseIterable, Identifiable {
    case yellow
    case red
    case green
    case blue

    var id: String { rawValue }

    var label: LocalizedStringResource {
        switch self {
        case .yellow: "黄"
        case .red: "赤"
        case .green: "緑"
        case .blue: "青"
        }
    }

    /// 色の値（書き込みの色の見本と同じ）
    var rgba: RGBAColor {
        switch self {
        case .yellow: .yellow
        case .red: .red
        case .green: .green
        case .blue: .blue
        }
    }
}

/// 円の大きさ。設定には名前で残す（あとで大きさを変えても、選んだものが生きるように）
enum CursorHighlightSize: String, CaseIterable, Identifiable {
    case small
    case medium
    case large

    var id: String { rawValue }

    var label: LocalizedStringResource {
        switch self {
        case .small: "小"
        case .medium: "中"
        case .large: "大"
        }
    }

    /// 円の直径（ポイント。14 ずつの差）
    var diameter: CGFloat {
        switch self {
        case .small: 24
        case .medium: 38
        case .large: 52
        }
    }
}

/// 文字を打っている間の円（macOS は、文字を打つとカーソルを隠すことがある）
enum TypingCircleMode: String, CaseIterable, Identifiable {
    /// 打っている間も出したままにする
    case always
    /// 打ち始めたら隠し、マウスを動かすかクリックしたら戻す
    case hidden

    var id: String { rawValue }

    var label: LocalizedStringResource {
        switch self {
        case .always: "常に表示"
        case .hidden: "隠す"
        }
    }
}

/// 1 回の録画で使う見た目と動き（録画を始めたときの設定を写したもの）
struct CursorHighlightStyle: Equatable {
    var color: CursorHighlightColor
    var size: CursorHighlightSize
    var typing: TypingCircleMode

    /// 円の塗りとふちの濃さ、ふちの太さ（どの色・大きさでも同じ）
    static let fillOpacity: CGFloat = 0.25
    static let strokeOpacity: CGFloat = 0.85
    static let strokeWidth: CGFloat = 1.5

    /// 波紋（円の直径に対する倍率・長さ・線の太さ。線は、広がりに合わせて太くなる）
    static let rippleStartScale: CGFloat = 0.4
    static let rippleEndScale: CGFloat = 1.5
    static let rippleDuration: TimeInterval = 0.5
    static let rippleLineWidth: CGFloat = 2.5
}

/// 初期設定（AppSettings.Defaults が使う）
enum CursorHighlightDefaults {
    static let isOn = false
    static let color: CursorHighlightColor = .blue
    static let size: CursorHighlightSize = .small
    static let typing: TypingCircleMode = .always
}

/// 画面の更新ごとに読むもの。クリックとキーは回数だけを見る（どのキーかは分からない）
struct CursorSample: Equatable {
    /// カーソルの指す点（スクリーン座標。左下が原点）
    var location: CGPoint
    var leftClicks: UInt32 = 0
    var rightClicks: UInt32 = 0
    var keyDowns: UInt32 = 0
    /// ⌘ か ⌃ を押しているか（押しながらのキーは、文字の入力とみなさない）
    var hasCommandOrControl = false
}

/// 円と波紋を、いつどこに出すかを決める
struct CursorHighlightTracker {
    struct Output: Equatable {
        /// 円の中心（出さないときは nil）
        var circle: CGPoint?
        /// 波紋を出す場所（出さないときは nil）
        var ripple: CGPoint?
    }

    private let area: CGRect
    private let typing: TypingCircleMode
    private var last: CursorSample
    private var isTyping = false

    /// area: 録画する範囲（スクリーン座標）。
    /// first: 始めたときの値。クリックとキーの回数はログインしてからの合計なので、ここから変わった分だけを見る
    init(area: CGRect, typing: TypingCircleMode, first: CursorSample) {
        self.area = area
        self.typing = typing
        last = first
    }

    /// panel: 録画に写らない操作パネルの場所（この上のクリックでは、波紋を出さない）
    mutating func update(_ sample: CursorSample, excluding panel: CGRect? = nil) -> Output {
        // 回数は一周することがあるので、大小ではなく、違うかだけを見る
        let clicked = sample.leftClicks != last.leftClicks || sample.rightClicks != last.rightClicks
        let moved = sample.location != last.location
        let typed = sample.keyDowns != last.keyDowns && !sample.hasCommandOrControl
        last = sample

        if clicked || moved {
            isTyping = false
        } else if typed, typing == .hidden {
            isTyping = true
        }

        let isInside = Self.contains(area, sample.location)
        let isOverPanel = panel.map { Self.contains($0, sample.location) } ?? false
        return Output(
            circle: isInside && !isTyping ? sample.location : nil,
            ripple: clicked && isInside && !isOverPanel ? sample.location : nil
        )
    }

    /// 範囲の中か。CGRect.contains は上の端の点を外と数えるので使わない
    /// （画面全体の録画で、カーソルを画面のいちばん上に当てたときに、円が消えないように）
    private static func contains(_ rect: CGRect, _ point: CGPoint) -> Bool {
        NSMouseInRect(point, rect, false)
    }
}
