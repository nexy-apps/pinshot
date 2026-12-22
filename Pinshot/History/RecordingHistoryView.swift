import AppKit
import SwiftUI

/// 録画の一覧（履歴のウィンドウの「録画」）。日付ごとに並べる。
/// 表示方法は、撮った画像の一覧と同じ 3 つ（大きいサムネイル・小さいサムネイル・リスト。切り替えはウィンドウの上の帯）。
/// 選び方と下の帯は、ほかの一覧と同じ。GIF にして上げた録画には、印を出す
struct RecordingHistoryView: View {
    @ObservedObject var store: RecordingStore
    @ObservedObject var model: RecordingHistoryViewModel
    @ObservedObject var settings = AppSettings.shared

    private var layout: HistoryLayout { settings.recordingHistoryLayout }

    var body: some View {
        VStack(spacing: 0) {
            if store.entries.isEmpty {
                HistoryEmptyState(
                    symbol: "record.circle",
                    title: "まだ録画はありません",
                    message: "メニューバーの「録画」から録画すると、止めたときにここに並びます。残す期間・本数・容量は、設定の「履歴」で決められます。"
                )
            } else {
                HistoryScrollContainer(onClearSelection: model.clearSelection) { content }
            }
            Divider()
            footer
        }
    }

    // MARK: - 表示方法ごとの並べ方

    private var groups: [(day: Date, entries: [RecordingHistoryEntry])] {
        CaptureHistoryRules.groupedByDay(store.entries)
    }

    private var content: some View {
        HistoryDayGroupedList(groups: groups, layout: layout, unit: .recording) { entry, compact in
            RecordingHistoryCell(entry: entry, model: model, compact: compact)
        } row: { entry in
            RecordingHistoryRow(entry: entry, model: model)
        }
    }

    // MARK: - 下の帯

    private var footer: some View {
        let selected = model.selectedEntries
        return HistoryFooter(
            selectedCount: selected.count,
            unit: .recording,
            summary: store.entries.isEmpty ? nil : String(localized: store.summaryText),
            hint: "ダブルクリックで浮かせて再生・⌘ / shift + クリックで複数選択",
            removeAll: { store.confirmRemoveAll() },
            clearSelection: { model.clearSelection() }
        ) {
            HistoryFooterButton(title: "浮かせる", symbol: "play.rectangle") { model.play(selected) }
            // 録画の窓の操作バーと同じ並び（コピー・保存・共有リンク）。共有リンクは名前と印で見分ける
            HistoryFooterButton(title: "MP4 をコピー", symbol: "film") { model.copyFiles(selected) }
                .help("動画（MP4）をクリップボードにコピー（ファイルとして貼り付け可能）")
            HistoryFooterButton(title: "GIF をコピー", symbol: "photo.on.rectangle") { model.copyGIF(selected) }
                .help("GIF を作成してクリップボードにコピー（画像やファイルとして貼り付け可能）")
            HistoryFooterButton(title: "GIF で保存", symbol: "photo.on.rectangle") { model.saveGIF(selected) }
            HistoryFooterButton(title: UploadDestinations.current.map { destination -> LocalizedStringResource in "\(destination.id.label) のリンク" } ?? LocalizedStringResource("共有リンク（1 つ）", defaultValue: "共有リンク"), symbol: "link") { model.copyLink(selected) }
                .help("GIF に変換してアップロードし、共有リンクをコピー（アップロード済みなら前回のリンクをコピー）")
            HistoryFooterButton(title: "Finder", symbol: "folder") { model.revealInFinder(selected) }
            HistoryFooterButton(title: "削除…", symbol: "trash", role: .destructive) { model.remove(selected) }
        }
    }
}

// MARK: - 1 本

/// サムネイルで並べるときの 1 本。compact は小さいサムネイル（長さ・容量の表示を省く）
private struct RecordingHistoryCell: View {
    let entry: RecordingHistoryEntry
    @ObservedObject var model: RecordingHistoryViewModel
    var compact = false

    private var isSelected: Bool { model.selection.contains(entry.id) }
    private var isHovered: Bool { model.hovered == entry.id }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 6) {
            HistoryGridThumbnail(image: model.thumbnail(for: entry), compact: compact, isSelected: isSelected, isHovered: isHovered) {
                RecordingItemButtons(entry: entry, model: model, onImage: true, compact: compact)
            }
            .overlay(alignment: .bottomLeading) { RecordingBadges(entry: entry, model: model).padding(6) }
            HStack(spacing: 6) {
                Text(CaptureHistoryRules.timeText(entry.date))
                    .font((compact ? Font.caption : Font.callout).monospacedDigit())
                Spacer(minLength: 4)
                if !compact {
                    Text(CaptureHistoryRules.byteText(Int(entry.bytes)))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 2)
        }
        .modifier(RecordingItemInteractions(entry: entry, model: model))
        .help("\(entry.name)・ダブルクリックで浮かせて再生")
        .onAppear { model.load(entry) }
    }
}

/// リストで並べるときの 1 行（小さい縮小画像・時刻・長さ・容量・GIF の印・ボタン）
private struct RecordingHistoryRow: View {
    let entry: RecordingHistoryEntry
    @ObservedObject var model: RecordingHistoryViewModel

    private var isSelected: Bool { model.selection.contains(entry.id) }
    private var isHovered: Bool { model.hovered == entry.id }

    var body: some View {
        HStack(spacing: 12) {
            HistoryThumbnail(image: model.thumbnail(for: entry), size: CGSize(width: 72, height: 46), placeholder: "record.circle")
            Text(CaptureHistoryRules.timeText(entry.date))
                .font(.body.monospacedDigit())
                .frame(width: 48, alignment: .leading)
            Text(model.durationText(for: entry) ?? "—")
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 44, alignment: .leading)
            Text(CaptureHistoryRules.byteText(Int(entry.bytes)))
                .font(.caption)
                .foregroundStyle(.secondary)
            RecordingBadges(entry: entry, model: model, onImage: false)
            Spacer(minLength: 8)
            // 選んでいてもいつも出す（この行を選んでいれば、選んでいるものすべてに効く）
            RecordingItemButtons(entry: entry, model: model)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .historyRowBackground(isSelected: isSelected, isHovered: isHovered)
        .modifier(RecordingItemInteractions(entry: entry, model: model))
        .onAppear { model.load(entry) }
    }
}

/// 縮小画像の右下に出す印（長さと、GIF にして上げた印）
private struct RecordingBadges: View {
    let entry: RecordingHistoryEntry
    @ObservedObject var model: RecordingHistoryViewModel
    @ObservedObject var uploads = UploadHistory.shared
    var onImage = true

    var body: some View {
        HStack(spacing: 4) {
            if let upload = model.upload(for: entry) {
                HistoryBadge(onImage: onImage) { Label(ExportKind.gif.badgeLabel, systemImage: "link") }
                    .help("GIF にして \(upload.destination.label) にアップロード済み（\(upload.link.pageURL.absoluteString)）。共有リンクのボタンからコピーできます")
            }
            if onImage, let duration = model.durationText(for: entry) {
                HistoryBadge { Text(duration).monospacedDigit() }
            }
        }
    }
}

/// 1 本の、浮かせる・コピー・リンクをコピー・Finder で表示・削除のボタン（この 1 本を選んでいれば、選んでいるものすべてに効く）
private struct RecordingItemButtons: View {
    let entry: RecordingHistoryEntry
    @ObservedObject var model: RecordingHistoryViewModel
    var onImage = false
    var compact = false

    var body: some View {
        HStack(spacing: 4) {
            HistoryHoverButton(symbol: "play.rectangle", help: "浮かせて再生", onImage: onImage) { model.play(model.targets(for: entry)) }
            if !compact {
                HistoryHoverButton(symbol: "film", help: "動画（MP4）をクリップボードにコピー", onImage: onImage) {
                    model.copyFiles(model.targets(for: entry))
                }
            }
            HistoryHoverButton(symbol: "link", help: "GIF に変換してアップロードし、共有リンクをコピー（アップロード済みなら前回のリンクをコピー）", onImage: onImage) {
                model.copyLink(model.targets(for: entry))
            }
            if !compact {
                HistoryHoverButton(symbol: "folder", help: "Finder で表示", onImage: onImage) { model.revealInFinder(model.targets(for: entry)) }
            }
            HistoryHoverButton(symbol: "trash", help: "削除…", onImage: onImage) { model.remove(model.targets(for: entry)) }
        }
    }
}

/// 1 本ぶんの共通の操作（乗せる・クリック・ダブルクリック・右クリック）。どの表示方法でも同じにする
private struct RecordingItemInteractions: ViewModifier {
    let entry: RecordingHistoryEntry
    @ObservedObject var model: RecordingHistoryViewModel

    func body(content: Content) -> some View {
        content
            .historyItemInteractions(
                id: entry.id,
                hovered: $model.hovered,
                onSelect: { model.click(entry, modifiers: $0) },
                onDoubleClick: { model.play(model.targets(for: entry)) }
            ) {
                menuItems(model.targets(for: entry))
            }
    }

    /// 右クリック（選んでいれば、選んでいるものすべてに。1 本ずつの操作は、2 本以上では押せない）
    @ViewBuilder
    private func menuItems(_ targets: [RecordingHistoryEntry]) -> some View {
        let count = targets.count
        let single = count == 1
        Button(count > 1 ? String(localized: "浮かせて再生（\(count) 本）") : String(localized: "浮かせて再生")) { model.play(targets) }
        Divider()
        Section("クリップボードにコピー") {
            Button(count > 1 ? String(localized: "動画（MP4）をコピー（\(count) 本）") : String(localized: "動画（MP4）をコピー")) { model.copyFiles(targets) }
            Button("GIF をコピー") { model.copyGIF(targets) }
                .disabled(!single)
        }
        Section(UploadDestinations.currentName.map { String(localized: "共有リンク（\($0)）") } ?? String(localized: "共有リンク（1 つ）", defaultValue: "共有リンク")) {
            Button(single && model.hasUploadedToCurrentDestination(targets[0]) ? "アップロード済みの GIF のリンクをコピー" : "GIF にしてアップロードし、リンクをコピー") { model.copyLink(targets) }
                .disabled(!single)
        }
        Divider()
        Button("MP4 で保存…") { model.saveMovie(targets) }
            .disabled(!single)
        Button("GIF で保存…") { model.saveGIF(targets) }
            .disabled(!single)
        Button(count > 1 ? String(localized: "Finder で表示（\(count) 本）") : String(localized: "Finder で表示")) { model.revealInFinder(targets) }
        Divider()
        Button(count > 1 ? String(localized: "削除（\(count) 本）…") : String(localized: "削除…"), role: .destructive) { model.remove(targets) }
    }
}
