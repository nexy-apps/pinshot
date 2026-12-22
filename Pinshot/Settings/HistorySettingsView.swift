import AppKit
import SwiftUI

/// 履歴（アプリが裏で残すもの）。撮った画像・読み取った文字・録画の残し方（残すか・期間・数）と、いまの量・操作を、
/// 種類ごとに 2 行の同じ形で並べる（縦に長くなりすぎないように。設定のウィンドウの幅は変わらないので、ほかのタブと同じ幅に収める）
struct HistorySettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var history = CaptureHistory.shared
    @ObservedObject var texts = TextHistory.shared
    @ObservedObject var recordings = RecordingStore.shared

    var body: some View {
        SettingsPane {
            Section {
                kindRow(
                    "撮った画像",
                    symbol: "photo.on.rectangle",
                    keeps: $settings.historyEnabled,
                    period: $settings.historyPeriod,
                    limit: $settings.historyLimit,
                    amount: String(localized: history.summaryText),
                    open: { CaptureHistoryWindowController.shared.show(tab: .images) },
                    folder: CaptureHistory.shared.folder,
                    canRemove: !history.entries.isEmpty,
                    removeAll: history.confirmRemoveAll
                )
                kindRow(
                    "読み取った文字",
                    symbol: "text.viewfinder",
                    keeps: $settings.textHistoryEnabled,
                    period: $settings.textHistoryPeriod,
                    limit: $settings.textHistoryLimit,
                    amount: String(localized: texts.summaryText),
                    open: { CaptureHistoryWindowController.shared.show(tab: .texts) },
                    folder: TextHistory.shared.folder,
                    canRemove: !texts.entries.isEmpty,
                    removeAll: texts.confirmRemoveAll
                )
                // 録画は、止めたあとに浮かせて再生するため、いつも残す
                kindRow(
                    "録画",
                    symbol: "record.circle",
                    keeps: nil,
                    period: $settings.recordingPeriod,
                    limit: $settings.recordingLimit,
                    sizeLimit: $settings.recordingSizeLimit,
                    amount: String(localized: recordings.summaryText),
                    open: { CaptureHistoryWindowController.shared.show(tab: .recordings) },
                    folder: recordings.folder,
                    canRemove: recordings.count > 0,
                    removeAll: recordings.confirmRemoveAll
                )
            } header: {
                SettingTitle("保存期間と上限", info: "履歴はすべてこの Mac 内（~/Library/Application Support/Pinshot）にのみ保存されます。期間を過ぎたものや上限を超えた古いものは自動で削除されます。録画は合計容量が上限を超えたときも古いものから削除されます（最新の録画と、浮かせて再生中の録画は残ります）。\n\nアップロード履歴（リンクとサムネイル）は最新の \(UploadHistoryRules.limit) 件まで残ります。履歴から外れた古いものも、アップロード先からは消えません。\n\n手元に残したいものは「保存」してください。保存した画像・GIF・動画は削除されません。")
            }
            Section("一覧の表示") {
                layoutPicker("撮った画像", selection: $settings.historyLayout)
                layoutPicker("読み取った文字", selection: $settings.textHistoryLayout)
                layoutPicker("録画", selection: $settings.recordingHistoryLayout)
                layoutPicker("アップロード履歴", selection: $settings.uploadHistoryLayout)
            }
        }
    }

    /// 1 種類ぶんの残し方（同じ形で 3 つ並べる）。
    /// 1 行目は 名前・いまの量・⋯・残す（スイッチ。録画は「いつも」）、2 行目は 残す期間・残す数（録画は容量も）
    private func kindRow<Period: SettingsOption, Limit: SettingsOption>(
        _ title: LocalizedStringResource,
        symbol: String,
        keeps: Binding<Bool>?,
        period: Binding<Period>,
        limit: Binding<Limit>,
        sizeLimit: Binding<RecordingSizeLimit>? = nil,
        amount: String,
        open: @escaping () -> Void,
        folder: URL,
        canRemove: Bool,
        removeAll: @escaping () -> Void
    ) -> some View {
        let enabled = keeps?.wrappedValue ?? true
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Label {
                    Text(title)
                } icon: {
                    Image(systemName: symbol)
                }
                .lineLimit(1)
                Spacer(minLength: 8)
                Text(amount)
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                actions(open: open, folder: folder, canRemove: canRemove, removeAll: removeAll)
                if let keeps {
                    Toggle(isOn: keeps) { Text(Self.keepLabel(title)) }
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .help(keeps.wrappedValue ? "履歴を残す（オフにすると新しく記録しません。すでにある履歴は残ります）" : "履歴を残さない")
                } else {
                    Text("いつも残す")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .help("録画は停止後に浮かせて再生するため、常に残します")
                }
            }
            HStack(spacing: 8) {
                fieldTitle("残す期間")
                compactPicker(period)
                fieldTitle("残す数")
                    .padding(.leading, 8)
                compactPicker(limit)
                if let sizeLimit {
                    fieldTitle("容量")
                        .padding(.leading, 8)
                    compactPicker(sizeLimit)
                        .help("合計容量がこれを超えると、古い録画から削除されます")
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, 26)
            .disabled(!enabled)
        }
        .padding(.vertical, 2)
    }

    // MARK: - 部品

    /// 「残す」のスイッチの名前（隠しているが、VoiceOver が読む）
    private static func keepLabel(_ title: LocalizedStringResource) -> LocalizedStringResource {
        "\(title)を残す"
    }

    private func fieldTitle(_ title: LocalizedStringResource) -> some View {
        Text(title)
            .font(.callout)
            .foregroundStyle(.secondary)
    }

    /// 小さな選択肢（名前は、前に置いた見出しで分かるので出さない）
    private func compactPicker<Option: SettingsOption>(_ selection: Binding<Option>) -> some View {
        Picker(selection: selection) {
            ForEach(Array(Option.allCases)) { option in
                Text(option.label).tag(option)
            }
        } label: {
            EmptyView()
        }
        .labelsHidden()
        .fixedSize()
    }

    /// 行の操作（一覧を開く・Finder で開く・すべて削除）をまとめたメニュー
    private func actions(open: @escaping () -> Void, folder: URL, canRemove: Bool, removeAll: @escaping () -> Void) -> some View {
        Menu {
            Button("一覧を開く…", action: open)
            Button("Finder で表示") {
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                NSWorkspace.shared.open(folder)
            }
            Divider()
            Button("すべて削除…", action: removeAll)
                .disabled(!canRemove)
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("一覧を開く・Finder で表示・すべて削除")
        .hoverRole()
    }

    /// 一覧の表示方法を選ぶ
    private func layoutPicker<Layout: HistoryLayoutOption>(_ title: LocalizedStringResource, selection: Binding<Layout>) -> some View {
        Picker(selection: selection) {
            ForEach(Layout.allCases) { layout in
                Label {
                    Text(layout.label)
                } icon: {
                    Image(systemName: layout.symbolName)
                }
                .tag(layout)
            }
        } label: {
            Text(title)
        }
    }
}
