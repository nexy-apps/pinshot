import AppKit

/// 上げたものの一覧の選択と操作（リンクをコピー・ブラウザで開く・削除）。
/// 選び方は、撮った画像・読み取った文字の一覧と同じ（クリック・⌘ + クリック・shift + クリック・⌘A・矢印キー）。
/// 選んでいるものがあるときは、選んでいるものすべてに対して行う
@MainActor
final class UploadHistoryViewModel: ObservableObject, HistoryListModel {
    let history: UploadHistory
    @Published private(set) var selection = ListSelection()
    /// マウスを乗せている 1 件
    @Published var hovered: UUID?
    let notice: HistoryNotice
    /// 縮小画像（読み込んだものを覚えておく）
    private let thumbnails = NSCache<NSUUID, NSImage>()

    init(history: UploadHistory, notice: HistoryNotice) {
        self.history = history
        self.notice = notice
    }

    var listedEntries: [UploadHistoryEntry] { history.entries }

    func updateSelection(_ change: (inout ListSelection) -> Void) {
        change(&selection)
    }

    func thumbnail(for entry: UploadHistoryEntry) -> NSImage? {
        if let cached = thumbnails.object(forKey: entry.id as NSUUID) { return cached }
        guard let image = history.thumbnail(for: entry) else { return nil }
        thumbnails.setObject(image, forKey: entry.id as NSUUID)
        return image
    }

    // MARK: - 操作

    /// リンクを format の形でコピーする（2 件以上は、1 行に 1 つずつ並べる）
    func copyLinks(_ entries: [UploadHistoryEntry], format: ShareLinkFormat) {
        guard !entries.isEmpty else { return }
        history.copyLinks(of: entries, format: format)
        notice.show(entries.count == 1 ? String(localized: "コピーしました") : String(localized: "\(entries.count) 件のリンクをコピーしました"))
    }

    /// 手元に残っている元のファイル（録画を GIF にして上げたものの、元の録画。まだ残っていれば）。
    /// 画像は上げるときに元のファイルを残していないので、いつも nil
    func localFile(for entry: UploadHistoryEntry) -> URL? {
        entry.sourceName.flatMap(RecordingStore.shared.file(named:))
    }

    /// 元のファイルが手元に残っているものがあるか（下の帯・右クリックに Finder を出すか）
    func hasLocalFile(_ entries: [UploadHistoryEntry]) -> Bool {
        entries.contains { localFile(for: $0) != nil }
    }

    /// 元のファイル（元の録画）を Finder で見せる（残っているものだけ）
    func revealInFinder(_ entries: [UploadHistoryEntry]) {
        let urls = entries.compactMap(localFile(for:))
        guard !urls.isEmpty else {
            notice.show(String(localized: "Finder で表示できるファイルがありません（画像は元のファイルを保存していません）"))
            return
        }
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }

    /// ブラウザで開く（たくさん開きすぎないよう、10 件まで）
    func openInBrowser(_ entries: [UploadHistoryEntry]) {
        entries.prefix(10).forEach(history.openInBrowser)
    }

    /// 削除する。上げる先からも消すか、一覧から外すだけかを選んでもらう
    func remove(_ entries: [UploadHistoryEntry]) {
        guard !entries.isEmpty else { return }
        let labels = Array(Set(entries.map(\.destination.label))).sorted().joined(separator: "・")
        let deletable = entries.filter { UploadDestinations.destination(for: $0.destination)?.capabilities.canDelete ?? false }

        // ほかのダイアログと同じ見た目にする（AppAlert。最初の選択肢が青い決定ボタン、キャンセルは esc）
        let detail = deletable.isEmpty
            ? String(localized: "履歴から削除します（\(labels) 上のデータはそのまま残ります）。")
            : String(localized: "「\(labels) からも削除」を選ぶと、\(labels) 上のデータも削除され、リンクを開いても見られなくなります。元に戻せません。\n「履歴からのみ削除」なら、\(labels) 上のデータは残ります。")
        let choices = deletable.isEmpty ? [String(localized: "履歴から削除")] : [String(localized: "\(labels) からも削除"), String(localized: "履歴からのみ削除")]
        // 数で語順が変わる言語があるので、文ごと訳す
        let message = entries.count == 1
            ? String(localized: "このリンクを削除しますか？")
            : String(localized: "\(entries.count) 件のリンクを削除しますか？")
        AppAlert.choose(
            message,
            detail: detail,
            choices: choices,
            in: CaptureHistoryWindowController.shared.window
        ) { [weak self] index in
            let fromDestination = !deletable.isEmpty && index == 0
            self?.removeNow(entries, fromDestination: fromDestination, labels: labels)
        }
    }

    private func removeNow(_ entries: [UploadHistoryEntry], fromDestination: Bool, labels: String) {
        if fromDestination { notice.show(String(localized: "\(labels) から削除しています…"), working: true) }
        Task {
            do {
                try await history.remove(entries, fromDestination: fromDestination)
                selection.remove(Set(entries.map(\.id)))
                notice.show(fromDestination ? String(localized: "\(labels) からも削除しました") : String(localized: "履歴から削除しました"))
            } catch {
                // 消せたものは一覧から外れ、消せなかったものは残る
                selection.remove(Set(entries.map(\.id)).subtracting(history.entries.map(\.id)))
                notice.clear()
                AppAlert.inform(String(localized: "\(labels) から削除できなかったものがあります"), detail: error.localizedDescription)
            }
        }
    }

    // MARK: - キー

    /// 一覧のキー操作。扱ったら true（リストのときだけ ↑ ↓ でも動かす。return はブラウザで開く）
    func handleKey(_ event: NSEvent) -> Bool {
        handleListKey(
            event,
            horizontal: true,
            vertical: AppSettings.shared.uploadHistoryLayout == .list,
            remove: { self.remove($0) },
            activate: { self.openInBrowser($0) },
            copy: { self.copyLinks($0, format: AppSettings.shared.shareLinkFormat) }
        )
    }
}
