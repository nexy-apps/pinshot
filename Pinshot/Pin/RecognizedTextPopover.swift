import AppKit
import Combine
import SwiftUI

/// 読み取り終えたときに、読み取った文字を画像の横に吹き出しで見せる。
/// クリップボードにはもう入っているので、見て確かめる・直してからもう一度コピーする・履歴で見る、ができる。
/// 時間では閉じない。初期設定では「閉じる」か esc でだけ閉じる（吹き出しのチェックボックスか設定で、外を押したら閉じるようにもできる）
@MainActor
final class RecognizedTextPopover: NSObject, NSPopoverDelegate {
    private let popover = NSPopover()
    private let model: RecognizedTextPopoverModel
    /// 閉じたとき（持ち主が手放す）
    var onClose: (() -> Void)?
    private var cancellables = Set<AnyCancellable>()

    init(text: String) {
        model = RecognizedTextPopoverModel(text: text)
        super.init()
        model.close = { [weak self] in self?.close() }
        // 外を押しても閉じない（applicationDefined）のが初期設定。外を押したら閉じる（transient）にもできる。
        // 吹き出しのチェックボックスで切り替えたら、出している吹き出しにもすぐ効かせる
        AppSettings.shared.$textPopoverClosesOnOutsideClick
            .sink { [weak self] closes in self?.popover.behavior = closes ? .transient : .applicationDefined }
            .store(in: &cancellables)
        popover.animates = true
        popover.delegate = self
        let hosting = NSHostingController(rootView: RecognizedTextPopoverView(model: model))
        // 吹き出しの大きさを中身の高さぴったりにする（大きく取られると中身が真ん中に置かれ、
        // 下に出したときに、画像と吹き出しの間が空いてしまう）
        hosting.sizingOptions = [.preferredContentSize]
        popover.contentViewController = hosting
    }

    var isShown: Bool { popover.isShown }

    /// rect（view の座標）の外の下に出す。下に場所がなければ、macOS が上などに向きを変える
    func show(relativeTo rect: NSRect, of view: NSView) {
        popover.show(relativeTo: rect, of: view, preferredEdge: view.isFlipped ? .maxY : .minY)
        // 直せるように、吹き出しに文字を打てるようにする
        popover.contentViewController?.view.window?.makeKey()
    }

    func close() {
        popover.performClose(nil)
    }

    func popoverDidClose(_ notification: Notification) {
        onClose?()
    }
}

/// 吹き出しの中の状態（直している文字・コピーしたか・更新したか）
@MainActor
final class RecognizedTextPopoverModel: ObservableObject {
    /// 押したあとに、ボタンで短く知らせること
    enum Feedback { case none, copied, updated }

    @Published var text: String
    @Published private(set) var feedback = Feedback.none
    /// 読み取ったときの文字（欄の高さを決める）
    let original: String
    /// いまクリップボードと履歴に入っている文字（直したかどうかは、これと比べる）
    @Published private(set) var savedText: String
    /// 読み取った文字の履歴（残さない設定のときは nil）
    private let entryID: UUID?
    var close: () -> Void = {}
    private var feedbackTask: Task<Void, Never>?

    init(text: String) {
        self.text = text
        original = text
        savedText = text
        entryID = TextHistory.shared.entry(withText: text)?.id
    }

    /// 直したまま、まだ更新していないか
    var isEdited: Bool { text != savedText }
    /// 一度でも直して更新したか
    var wasUpdated: Bool { savedText != original }
    /// 履歴に残っているか（残っていれば、直すと履歴も更新する）
    var hasHistoryEntry: Bool {
        entryID.map { id in TextHistory.shared.entries.contains { $0.id == id } } ?? false
    }

    /// 吹き出しの幅（文字が多いときは広げて、縦に長くなりすぎないようにする）
    var width: CGFloat { original.count > 240 ? 500 : 380 }
    /// 文字の欄の高さの上限（超えたらスクロール）
    private let maxEditorHeight: CGFloat = 300
    /// 文字の欄の余白（EditableText のまわりの padding）
    static let editorPadding: CGFloat = 6

    /// 文字を全部見せるのに要る、文字の欄の高さ（折り返しも含めて測る）
    private var fittingEditorHeight: CGFloat {
        let boxWidth = width - 14 * 2 - Self.editorPadding * 2
        return EditableText.fittingHeight(for: text, width: boxWidth) + Self.editorPadding * 2
    }

    /// 文字の欄の高さとスクロールの要否を 1 回の計測で決める
    var editorLayout: (height: CGFloat, needsScroll: Bool) {
        let fitting = fittingEditorHeight
        return (min(max(fitting, 56), maxEditorHeight), fitting > maxEditorHeight)
    }

    /// コピーする。直していれば、履歴の文字も直したものに更新してからコピーする
    func copy() {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return NSSound.beep() }
        let edited = isEdited
        let history = TextHistory.shared
        if edited, let entryID, hasHistoryEntry {
            history.replaceText(of: entryID, with: text)
        }
        history.copy(text)
        savedText = text
        feedback = edited ? .updated : .copied
        feedbackTask?.cancel()
        feedbackTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            self?.feedback = .none
        }
    }

    /// 履歴のウィンドウで、この文字を選んで見せる
    func showInHistory() {
        close()
        CaptureHistoryWindowController.shared.show(tab: .texts, selecting: entryID)
    }
}

private struct RecognizedTextPopoverView: View {
    @ObservedObject var model: RecognizedTextPopoverModel
    @ObservedObject var settings = AppSettings.shared

    var body: some View {
        let editorLayout = model.editorLayout
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Label("読み取った文字", systemImage: "text.viewfinder")
                    .font(.headline)
                // 多いときは、スクロールで続きがあることも出す
                Text(editorLayout.needsScroll ? String(localized: "\(TextHistoryRules.countText(model.text))（スクロールで続きを表示）") : TextHistoryRules.countText(model.text))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                // すぐ閉じるか（外を押したら閉じるか）を、吹き出しからも切り替えられるようにする（設定の「画像」と同じもの）
                Toggle("外をクリックしたら閉じる", isOn: $settings.textPopoverClosesOnOutsideClick)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                    .font(.caption)
                    .fixedSize()
                    .hoverHint("オンにすると吹き出しの外をクリックしたときに閉じます。オフなら「閉じる」または esc キーで閉じるまで表示したままにします（設定の「画像」と連動）")
                    .hoverRole()
            }
            // 背景は透けない色にする（吹き出しは半透明なので、そのままだと後ろの画像が透けて読みにくい）
            EditableText(text: $model.text, extraMenuItems: [
                EditableTextMenuItem(title: String(localized: "全文をコピー"), symbol: "doc.on.doc") { model.copy() },
            ])
                .padding(RecognizedTextPopoverModel.editorPadding)
                .frame(height: editorLayout.height)
                .framedBox(fill: Color(nsColor: .textBackgroundColor))
            status
            HStack(spacing: 8) {
                if model.hasHistoryEntry {
                    // リンクの形（青い細い文字）は、半透明の吹き出しの上では読みにくいので、ふつうのボタンにする
                    Button { model.showInHistory() } label: {
                        Label("履歴で見る", systemImage: "clock.arrow.circlepath")
                    }
                    .hoverHint("この文字を選択した状態で履歴を開く")
                    .hoverRole()
                }
                Spacer(minLength: 8)
                Button("閉じる") { model.close() }
                    .keyboardShortcut(.cancelAction)
                    .hoverRole()
                Button { model.copy() } label: {
                    Label(copyTitle, systemImage: copySymbol)
                        .frame(minWidth: 120)
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.return, modifiers: .command)
                .hoverHint(model.isEdited && model.hasHistoryEntry ? "編集内容で履歴を更新してコピー（⌘↩）" : "コピー（⌘↩）")
                .hoverRole()
            }
        }
        .padding(14)
        .frame(width: model.width)
        .fixedSize(horizontal: false, vertical: true)
        .animation(.easeOut(duration: 0.15), value: model.feedback)
        .animation(.easeOut(duration: 0.15), value: model.isEdited)
    }

    /// ボタンの名前（直したら「更新してコピー」。押した直後は、したことを出す）
    private var copyTitle: String {
        switch model.feedback {
        case .updated: return String(localized: "更新しました")
        case .copied: return String(localized: "コピーしました")
        case .none:
            guard model.isEdited else { return String(localized: "コピー") }
            return model.hasHistoryEntry ? String(localized: "更新してコピー") : String(localized: "編集してコピー")
        }
    }

    private var copySymbol: String {
        if model.feedback != .none { return "checkmark" }
        return model.isEdited ? "arrow.triangle.2.circlepath" : "doc.on.doc"
    }

    /// いまの状態（コピー済み・直している途中・更新済み）
    @ViewBuilder
    private var status: some View {
        let history = model.hasHistoryEntry
        if model.isEdited {
            EditStatusLine(
                text: history ? String(localized: "編集中です。「更新してコピー」で、編集内容を履歴とクリップボードに反映します。") : String(localized: "編集中です。「編集してコピー」で、編集した文字をクリップボードにコピーします。"),
                symbol: "pencil.circle.fill",
                tint: .orange
            )
        } else if model.wasUpdated {
            EditStatusLine(text: history ? String(localized: "編集内容で履歴とクリップボードを更新しました。") : String(localized: "編集した文字をクリップボードにコピーしました。"), symbol: "checkmark.circle.fill", tint: .green)
        } else {
            EditStatusLine(text: history ? String(localized: "クリップボードにコピーしました。編集すると履歴も更新できます。") : String(localized: "クリップボードにコピーしました。編集してからコピーし直せます。"), symbol: "checkmark.circle.fill", tint: .green)
        }
    }
}
