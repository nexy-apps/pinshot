import SwiftUI

/// 撮った画像の履歴の一覧。日付ごとに縮小画像を並べる（表示方法の切り替えは、ウィンドウの上の帯）
struct CaptureHistoryView: View {
    @ObservedObject var history: CaptureHistory
    @ObservedObject var model: CaptureHistoryViewModel
    @ObservedObject var settings = AppSettings.shared

    private var layout: HistoryLayout { settings.historyLayout }

    var body: some View {
        VStack(spacing: 0) {
            if history.entries.isEmpty {
                emptyState
            } else {
                HistoryScrollContainer(onClearSelection: model.clearSelection) { content }
            }
            Divider()
            footer
        }
    }

    // MARK: - 表示方法ごとの並べ方

    private var groups: [(day: Date, entries: [CaptureHistoryEntry])] {
        CaptureHistoryRules.groupedByDay(history.entries)
    }

    private var content: some View {
        HistoryDayGroupedList(groups: groups, layout: layout, unit: .image) { entry, compact in
            CaptureHistoryCell(entry: entry, model: model, compact: compact)
        } row: { entry in
            CaptureHistoryRow(entry: entry, model: model)
        }
    }

    // MARK: - 部品

    private var emptyState: some View {
        HistoryEmptyState(
            symbol: "photo.on.rectangle.angled",
            title: settings.historyEnabled ? "まだ撮った画像はありません" : "撮った画像を残さない設定になっています",
            message: settings.historyEnabled
                ? "撮った画像は、ここに日付ごとに並びます。\nダブルクリックで、もう一度浮かせられます。"
                : "設定の「履歴」で「撮った画像」のスイッチをオンにすると、撮った画像がここに並びます。",
            enable: settings.historyEnabled ? nil : { settings.historyEnabled = true }
        )
    }

    /// 下の帯。選んでいるときは選んだものへの操作、選んでいないときは枚数と説明
    private var footer: some View {
        let selected = model.selectedEntries
        return HistoryFooter(
            selectedCount: selected.count,
            unit: .image,
            summary: history.entries.isEmpty ? nil : String(localized: history.summaryText),
            hint: "ダブルクリックで浮かせる・⌘ / shift + クリックで複数選ぶ・ドラッグでほかのアプリへ",
            removeAll: history.confirmRemoveAll,
            clearSelection: model.clearSelection
        ) {
            HistoryFooterButton(title: "浮かせる", symbol: "pin") { model.pin(selected) }
            if selected.count == 1, let first = selected.first {
                HistoryFooterButton(title: "コピー", symbol: "doc.on.doc") { model.copy(first) }
            }
            HistoryFooterButton(title: "保存…", symbol: "square.and.arrow.down") { model.save(selected) }
            // 録画の一覧と同じく、削除の手前に Finder で表示を置く（履歴の画像のファイルを見せる）
            HistoryFooterButton(title: "Finder", symbol: "folder") { model.revealInFinder(selected) }
            HistoryFooterButton(title: "削除", symbol: "trash", role: .destructive) { model.remove(selected) }
        }
    }
}

/// 1 枚ぶんの共通の操作（乗せる・クリック・ダブルクリック・ドラッグ・右クリック）。どの表示方法でも同じにする
private struct HistoryItemInteractions: ViewModifier {
    let entry: CaptureHistoryEntry
    @ObservedObject var model: CaptureHistoryViewModel

    func body(content: Content) -> some View {
        content
            .historyItemInteractions(
                id: entry.id,
                hovered: $model.hovered,
                onSelect: { model.click(entry, modifiers: $0) },
                onDoubleClick: { model.pin(model.targets(for: entry)) }
            ) {
                HistoryContextMenu(entry: entry, model: model)
            }
            .onDrag {
                NSItemProvider(contentsOf: model.history.imageURL(for: entry)) ?? NSItemProvider()
            }
    }
}

/// 右クリックのメニュー（選んでいる 1 枚を右クリックしたときは、選んでいるものすべてが対象）
private struct HistoryContextMenu: View {
    let entry: CaptureHistoryEntry
    @ObservedObject var model: CaptureHistoryViewModel

    var body: some View {
        let targets = model.targets(for: entry)
        let count = targets.count
        Button(count > 1 ? String(localized: "浮かせる（\(count) 枚）") : String(localized: "浮かせる")) { model.pin(targets) }
        if count == 1 {
            Button("コピー") { model.copy(entry) }
            Button("文字をコピー") { model.copyText(entry) }
            Button("アップロードしてリンクをコピー") { model.upload(entry) }
        }
        Button(count > 1 ? String(localized: "保存（\(count) 枚）…") : String(localized: "保存…")) { model.save(targets) }
        Button(count > 1 ? String(localized: "Finder で表示（\(count) 枚）") : String(localized: "Finder で表示")) { model.revealInFinder(targets) }
        Divider()
        Button(count > 1 ? String(localized: "履歴から削除（\(count) 枚）") : String(localized: "履歴から削除"), role: .destructive) { model.remove(targets) }
    }
}

/// 浮かせる・コピー・消すのボタン（onImage は縮小画像の上に重ねるとき）
private struct HistoryItemButtons: View {
    let entry: CaptureHistoryEntry
    @ObservedObject var model: CaptureHistoryViewModel
    var onImage = false

    var body: some View {
        HStack(spacing: 4) {
            HistoryHoverButton(symbol: "pin", help: "浮かせる", onImage: onImage) { model.pin(model.targets(for: entry)) }
            HistoryHoverButton(symbol: "doc.on.doc", help: "コピー", onImage: onImage) { model.copy(entry) }
            HistoryHoverButton(symbol: "trash", help: "履歴から削除", onImage: onImage) { model.remove(model.targets(for: entry)) }
        }
    }
}

/// サムネイルで並べるときの 1 枚。compact は小さいサムネイル（大きさの表示を省く）
private struct CaptureHistoryCell: View {
    let entry: CaptureHistoryEntry
    @ObservedObject var model: CaptureHistoryViewModel
    var compact = false

    private var isSelected: Bool { model.selection.contains(entry.id) }
    private var isHovered: Bool { model.hovered == entry.id }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 6) {
            thumbnail
            HStack(spacing: 6) {
                Text(CaptureHistoryRules.timeText(entry.date))
                    .font((compact ? Font.caption : Font.callout).monospacedDigit())
                Spacer(minLength: 4)
                if !compact {
                    Text(CaptureHistoryRules.sizeText(entry))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 2)
        }
        .modifier(HistoryItemInteractions(entry: entry, model: model))
        .help("\(CaptureHistoryRules.shortTitle(entry))・ダブルクリックで浮かせる")
    }

    private var thumbnail: some View {
        HistoryGridThumbnail(image: model.thumbnail(for: entry), compact: compact, isSelected: isSelected, isHovered: isHovered) {
            HistoryItemButtons(entry: entry, model: model, onImage: true)
        }
    }
}

/// リストで並べるときの 1 行（小さい縮小画像・時刻・大きさ・容量）
private struct CaptureHistoryRow: View {
    let entry: CaptureHistoryEntry
    @ObservedObject var model: CaptureHistoryViewModel

    private var isSelected: Bool { model.selection.contains(entry.id) }
    private var isHovered: Bool { model.hovered == entry.id }

    var body: some View {
        HStack(spacing: 12) {
            HistoryThumbnail(image: model.thumbnail(for: entry), size: CGSize(width: 72, height: 46))
            Text(CaptureHistoryRules.timeText(entry.date))
                .font(.body.monospacedDigit())
                .frame(width: 48, alignment: .leading)
            Text(CaptureHistoryRules.sizeText(entry))
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            HistoryItemButtons(entry: entry, model: model)
            Text(CaptureHistoryRules.byteText(entry.byteCount))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 64, alignment: .trailing)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .historyRowBackground(isSelected: isSelected, isHovered: isHovered)
        .modifier(HistoryItemInteractions(entry: entry, model: model))
    }
}
