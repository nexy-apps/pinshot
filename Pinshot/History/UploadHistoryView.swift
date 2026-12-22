import AppKit
import SwiftUI

/// 上げたものの一覧（履歴のウィンドウの「共有」）。日付ごとに並べる。
/// 表示方法は、撮った画像の一覧と同じ 3 つ（大きいサムネイル・小さいサムネイル・リスト。切り替えはウィンドウの上の帯）。
/// 選び方と下の帯は、撮った画像・読み取った文字の一覧と同じ
struct UploadHistoryView: View {
    @ObservedObject var history: UploadHistory
    @ObservedObject var model: UploadHistoryViewModel
    @ObservedObject var settings = AppSettings.shared

    private var layout: HistoryLayout { settings.uploadHistoryLayout }

    var body: some View {
        VStack(spacing: 0) {
            if history.entries.isEmpty {
                HistoryEmptyState(
                    symbol: "link",
                    title: "まだアップロードしたものはありません",
                    message: "浮かせた画像を右クリック（または操作バーの「…」）し、「アップロードしてリンクをコピー」（⌘U）を実行すると、ここに並びます。アップロード先は設定の「共有」で選べます。"
                )
            } else {
                HistoryScrollContainer(onClearSelection: model.clearSelection) { content }
            }
            Divider()
            footer
        }
    }

    // MARK: - 表示方法ごとの並べ方

    private var groups: [(day: Date, entries: [UploadHistoryEntry])] {
        CaptureHistoryRules.groupedByDay(history.entries)
    }

    private var content: some View {
        HistoryDayGroupedList(groups: groups, layout: layout, unit: .item) { entry, compact in
            UploadHistoryCell(entry: entry, model: model, compact: compact)
        } row: { entry in
            UploadHistoryRow(entry: entry, model: model)
        }
    }

    // MARK: - 下の帯

    private var footer: some View {
        let selected = model.selectedEntries
        return HistoryFooter(
            selectedCount: selected.count,
            unit: .item,
            summary: history.entries.isEmpty ? nil : HistoryCountUnit.item.countText(history.entries.count),
            hint: "ダブルクリックでブラウザで開く・⌘ / shift + クリックで複数選択",
            removeAll: { model.remove(history.entries) },
            clearSelection: { model.clearSelection() }
        ) {
            HistoryFooterButton(title: "コピー", symbol: "doc.on.doc") {
                model.copyLinks(selected, format: settings.shareLinkFormat)
            }
            .help("\(String(localized: settings.shareLinkFormat.shortLabel)) をコピー（2 件以上は 1 行に 1 つずつ）")
            HistoryFooterButton(title: "ブラウザで開く", symbol: "safari") { model.openInBrowser(selected) }
            // 手元に元のファイル（録画から作って上げた GIF の、元の録画）が残っているときだけ。ほかの一覧と同じく、削除の手前
            if model.hasLocalFile(selected) {
                HistoryFooterButton(title: "Finder", symbol: "folder") { model.revealInFinder(selected) }
                    .help("元の録画を Finder で表示")
            }
            HistoryFooterButton(title: "削除…", symbol: "trash", role: .destructive) { model.remove(selected) }
        }
    }
}

// MARK: - 1 件

/// サムネイルで並べるときの 1 件。compact は小さいサムネイル（リンクの表示を省く）
private struct UploadHistoryCell: View {
    let entry: UploadHistoryEntry
    @ObservedObject var model: UploadHistoryViewModel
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
                Text(entry.destination.label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 2)
            if !compact {
                Text(UploadHistoryRules.shortLink(entry.link.pageURL))
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.horizontal, 2)
            }
        }
        .modifier(UploadItemInteractions(entry: entry, model: model))
        .help("\(entry.link.pageURL.absoluteString)・ダブルクリックでブラウザで開く")
    }

    private var thumbnail: some View {
        // 撮った画像の一覧と同じく、乗せている間だけ縮小画像の上にボタンを出す
        HistoryGridThumbnail(image: model.thumbnail(for: entry), compact: compact, isSelected: isSelected, isHovered: isHovered) {
            UploadItemButtons(entry: entry, model: model, onImage: true)
        }
        // 画像か GIF か（乗せたときのボタンは右に出るので、左下に置く）
        .overlay(alignment: .bottomLeading) { UploadKindBadge(kind: entry.kind).padding(6) }
    }
}

/// リストで並べるときの 1 行（小さい縮小画像・時刻・リンク・上げる先・ボタン）
private struct UploadHistoryRow: View {
    let entry: UploadHistoryEntry
    @ObservedObject var model: UploadHistoryViewModel

    private var isSelected: Bool { model.selection.contains(entry.id) }
    private var isHovered: Bool { model.hovered == entry.id }

    var body: some View {
        HStack(spacing: 12) {
            HistoryThumbnail(image: model.thumbnail(for: entry), size: CGSize(width: 72, height: 46), placeholder: "photo")
            Text(CaptureHistoryRules.timeText(entry.date))
                .font(.body.monospacedDigit())
                .frame(width: 48, alignment: .leading)
            // 画像か GIF か（幅をそろえて、リンクの書き出しが行ごとにずれないようにする）
            UploadKindBadge(kind: entry.kind, onImage: false)
                .frame(width: 36, alignment: .leading)
            Text(entry.link.pageURL.absoluteString)
                .font(.callout.monospaced())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 8)
            Text(entry.destination.label)
                .font(.caption)
                .foregroundStyle(.secondary)
            // 選んでいてもいつも出す（この行を選んでいれば、選んでいるものすべてに効く）
            UploadItemButtons(entry: entry, model: model)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .historyRowBackground(isSelected: isSelected, isHovered: isHovered)
        .modifier(UploadItemInteractions(entry: entry, model: model))
    }
}

/// 上げたものの種類の印（「PNG」「GIF」。画像と、録画から作った GIF を見分ける）
private struct UploadKindBadge: View {
    let kind: ExportKind
    var onImage = true

    var body: some View {
        HistoryBadge(onImage: onImage) { Text(kind.badgeLabel) }
            .help(Text(kind == .gif ? "GIF（録画から変換してアップロードしたもの）" : kind.label))
    }
}

/// 1 件の、コピー・ブラウザで開く・削除のボタン（この 1 件を選んでいれば、選んでいるものすべてに効く）
private struct UploadItemButtons: View {
    let entry: UploadHistoryEntry
    @ObservedObject var model: UploadHistoryViewModel
    @ObservedObject var settings = AppSettings.shared
    var onImage = false

    var body: some View {
        HStack(spacing: 4) {
            HistoryHoverButton(symbol: "doc.on.doc", help: "\(String(localized: settings.shareLinkFormat.shortLabel)) をコピー（形式は設定の「共有」で変更可能）", onImage: onImage) {
                model.copyLinks(model.targets(for: entry), format: settings.shareLinkFormat)
            }
            HistoryHoverButton(symbol: "safari", help: "ブラウザで開く", onImage: onImage) { model.openInBrowser(model.targets(for: entry)) }
            HistoryHoverButton(symbol: "trash", help: "削除…", onImage: onImage) { model.remove(model.targets(for: entry)) }
        }
    }
}

/// 1 件ぶんの共通の操作（乗せる・クリック・ダブルクリック・右クリック）。どの表示方法でも同じにする
private struct UploadItemInteractions: ViewModifier {
    let entry: UploadHistoryEntry
    @ObservedObject var model: UploadHistoryViewModel

    func body(content: Content) -> some View {
        content
            .historyItemInteractions(
                id: entry.id,
                hovered: $model.hovered,
                onSelect: { model.click(entry, modifiers: $0) },
                onDoubleClick: { model.openInBrowser(model.targets(for: entry)) }
            ) {
                menuItems(model.targets(for: entry))
            }
    }

    /// 右クリック（選んでいれば、選んでいるものすべてに）
    @ViewBuilder
    private func menuItems(_ targets: [UploadHistoryEntry]) -> some View {
        let count = targets.count
        ForEach(ShareLinkFormat.allCases) { format in
            let label = String(localized: format.shortLabel)
            Button(count > 1 ? String(localized: "\(label) をコピー（\(count) 件）") : String(localized: "\(label) をコピー")) {
                model.copyLinks(targets, format: format)
            }
            .disabled(format != .page && targets.allSatisfy { $0.link.directURL == nil })
        }
        Divider()
        Button(count > 1 ? String(localized: "ブラウザで開く（\(count) 件）") : String(localized: "ブラウザで開く")) { model.openInBrowser(targets) }
        if model.hasLocalFile(targets) {
            Button("元の録画を Finder で表示") { model.revealInFinder(targets) }
        }
        Divider()
        Button(count > 1 ? String(localized: "削除（\(count) 件）…") : String(localized: "削除…"), role: .destructive) { model.remove(targets) }
    }
}
