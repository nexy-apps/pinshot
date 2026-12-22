import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// 保存（保存の仕方・保存先とその中の分け方）。
/// ここで決めるのは、利用者が「保存」したものの行き先。アプリが裏で残すもの（履歴・録画）は、設定の「履歴」で決める。
/// 浮かせた画像の背景は、ツールバーの背景のボタンで決める（「次の画像にも使う」で、これから浮かせる画像の初期設定にもなる）
struct ExportSettingsView: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        SettingsPane {
            Section {
                OptionPicker("保存方法", selection: $settings.saveMode)
                LabeledContent(settings.saveMode == .folder ? "保存先" : "最初に開くフォルダ") {
                    folderMenu
                }
                Toggle("種類ごとにフォルダを分ける（Images・GIF・Videos）", isOn: $settings.separatesSaveFoldersByKind)
                Toggle("月ごとにフォルダを分ける", isOn: $settings.separatesSaveFoldersByMonth)
                LabeledContent("保存される場所の例") {
                    let now = Date()
                    VStack(alignment: .trailing, spacing: 2) {
                        ForEach(ExportKind.allCases) { kind in
                            Text(example(for: kind, date: now))
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.head)
                        }
                    }
                }
            } header: {
                SettingTitle("保存", info: "「決めたフォルダにすぐ保存」では、保存先フォルダ（フォルダ分けがオンのときはその中のサブフォルダ。なければ自動で作成します）にすぐ書き出します。「毎回、保存先を聞く」では、保存するたびに場所を確認し、最初は指定したフォルダを開きます。\n\nファイル名は画像が「Pinshot 日付 時刻」、録画とその GIF が「Pinshot Recording 日付 時刻」になるため、フォルダを分けなくても種類を見分けられます。保存したファイルを Pinshot が削除することはありません。")
            }
        }
    }

    /// 保存先のポップアップメニュー（macOS で一般的な形。Safari の「ファイルの保存先」と同じ）。
    /// ボタンにはフォルダのアイコンと名前、押すと 今のフォルダ・Finder で表示・その他…（・初期設定に戻す）
    private var folderMenu: some View {
        let folder = settings.saveFolder
        let isDefault = folder.standardizedFileURL == AppSettings.defaultSaveFolder.standardizedFileURL
        return Menu {
            Button {
            } label: {
                Label(folder.lastPathComponent, systemImage: "checkmark")
            }
            .disabled(true)
            Divider()
            Button("Finder で表示") {
                // まだ保存していなくても開けるよう、なければ作る
                NSWorkspace.shared.open(settings.prepareSaveFolder())
            }
            Button("その他…") { chooseFolder() }
            if !isDefault {
                Divider()
                Button("初期設定に戻す（\(SaveLocation.displayPath(AppSettings.defaultSaveFolder))）") {
                    settings.saveFolder = AppSettings.defaultSaveFolder
                    settings.prepareSaveFolder()
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(nsImage: Self.folderIcon(folder))
                Text(folder.lastPathComponent)
                    .lineLimit(1)
            }
        }
        .fixedSize()
        .help(SaveLocation.displayPath(folder))
        .hoverRole()
    }

    /// フォルダのアイコン（Finder と同じもの。まだないときは、ふつうのフォルダのアイコン。小さく）
    private static func folderIcon(_ url: URL) -> NSImage {
        let raw = FileManager.default.fileExists(atPath: url.path)
            ? NSWorkspace.shared.icon(forFile: url.path)
            : NSWorkspace.shared.icon(for: .folder)
        let icon = (raw.copy() as? NSImage) ?? raw
        icon.size = NSSize(width: 16, height: 16)
        return icon
    }

    /// kind を保存したときの場所の例（同じ時刻から作る）
    private func example(for kind: ExportKind, date: Date) -> String {
        let name = kind == .image
            ? ImageExporter.fileName(for: date)
            : RecordingRules.fileName(for: date, extension: kind.fileExtension)
        return SaveLocation.displayPath(settings.saveFolder(for: kind).appendingPathComponent(name))
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = settings.saveFolder
        panel.message = String(localized: "画像・GIF・動画の保存先フォルダを選んでください")
        panel.prompt = String(localized: "選ぶ")
        let apply: (NSApplication.ModalResponse) -> Void = { response in
            if response == .OK, let url = panel.url {
                settings.saveFolder = url
            }
        }
        if let window = NSApp.keyWindow {
            panel.beginSheetModal(for: window, completionHandler: apply)
        } else {
            panel.begin(completionHandler: apply)
        }
    }
}
