import AppKit
import SwiftUI

/// 共有リンク（上げる先とログイン・コピーする形）。
/// 上げたものは、利用者のアカウントの保存先に入る（Pinshot のサーバーは通らない）
struct ShareSettingsView: View {
    @ObservedObject var settings: AppSettings
    @StateObject private var account = UploadAccountModel()

    var body: some View {
        SettingsPane {
            Section {
                destinationPicker
                if let id = settings.uploadDestination, let destination = UploadDestinations.destination(for: id) {
                    accountRow(id, style: destination.signInStyle)
                }
            } header: {
                SettingTitle("共有リンク", info: "画像をアップロードして、共有リンクをクリップボードにコピーします。チャットや Web ページなどに貼り付けると、その場で画像が表示されます。\n\nアップロード先はお使いのアカウントの保存先です（Pinshot のサーバーは経由しません）。リンクを知っている人は誰でも閲覧できます。\n\n画像の右クリックメニュー（または操作バーの「…」）の「アップロードしてリンクをコピー」（⌘U）でアップロードできます。")
            }

            Section {
                OptionPicker(
                    "コピーするリンクの形式",
                    info: "「画像の URL」と「Markdown」は、貼り付けるとその場で画像が表示されます。画像の直接 URL に対応していないアップロード先では、ページの URL になります。",
                    selection: $settings.shareLinkFormat
                )
                Toggle(isOn: autoUploadBinding) {
                    SettingTitle("撮ったら自動でアップロードする", info: "キャプチャするたびに、撮ったままの画像（書き込み前）をすぐにアップロードして共有リンクをコピーします。初期設定はオフです。\n\n撮った画像が外部サービスに送信されるため、パスワードや個人情報が写っていないかご注意ください。「キャプチャ・録画後にクリップボードにもコピーする」もオンのときは、アップロード完了後にクリップボードがリンクに置き換わります。")
                }
                .disabled(settings.uploadDestination == nil)
                Toggle(isOn: notifyBinding) {
                    SettingTitle("アップロード完了時に通知する", info: "アップロードが完了したときや失敗したときに、macOS の通知を表示します。通知をクリックすると、リンクをブラウザで開きます。初回のアップロード時に、macOS が通知の許可を求めます。")
                }
                LabeledContent(String(localized: "アップロード履歴（項目）", defaultValue: "アップロード履歴")) {
                    Button("一覧を開く…") { CaptureHistoryWindowController.shared.show(tab: .uploads) }
                        .hoverRole()
                }
            } header: {
                Text("アップロード設定")
            }
        }
        .onAppear { account.refresh(for: settings.uploadDestination) }
        // 案内の窓でつないだ・やめたら、表示を直す
        .onReceive(NotificationCenter.default.publisher(for: .uploadAccountDidChange)) { _ in
            account.refresh(for: settings.uploadDestination)
        }
        .onChange(of: settings.uploadDestination) { _, id in
            account.refresh(for: id)
            // Gyazo を選んで、まだつないでいなければ、つなぐまでの案内を出す
            if let id, let destination = UploadDestinations.destination(for: id),
               destination.signInStyle == .pastedToken, !destination.isSignedIn {
                GyazoSetupWindowController.shared.show()
            }
        }
    }

    /// 自動で上げる。オンにするときは、画像が外に送られることを確かめる
    private var autoUploadBinding: Binding<Bool> {
        Binding(
            get: { settings.autoUploadCaptures },
            set: { enabled in
                guard enabled else {
                    settings.autoUploadCaptures = false
                    return
                }
                let label = UploadDestinations.currentName ?? String(localized: "アップロード先")
                AppAlert.confirm(
                    String(localized: "キャプチャするたびに \(label) へ自動でアップロードしますか？"),
                    detail: String(localized: "撮った画像はすぐに \(label) へ送信され、リンクを知っている人なら誰でも閲覧できるようになります。パスワードや個人情報が写っていないかご注意ください。設定からいつでもオフにできます。"),
                    confirmTitle: String(localized: "自動でアップロード")
                ) {
                    settings.autoUploadCaptures = true
                }
            }
        )
    }

    /// 通知する。オンにしたら、macOS に通知の許可を求める
    private var notifyBinding: Binding<Bool> {
        Binding(
            get: { settings.notifiesUploads },
            set: { enabled in
                settings.notifiesUploads = enabled
                if enabled { UploadNotifier.shared.requestPermission() }
            }
        )
    }

    /// 上げる先（なし・Gyazo など）
    private var destinationPicker: some View {
        Picker(selection: $settings.uploadDestination) {
            Text("なし").tag(UploadDestinationID?.none)
            ForEach(UploadDestinations.available) { id in
                Text(id.label).tag(UploadDestinationID?.some(id))
            }
        } label: {
            SettingTitle("アップロード先", info: "Gyazo：ご自身の Gyazo アカウントにアップロードされます（リンクを知っている人は誰でも閲覧できる設定になります）。動画（MP4）には対応していないため、録画は録画ウィンドウから GIF に変換してアップロードします。")
        }
    }

    /// ログインの状態と、ログイン・ログアウトのボタン
    private func accountRow(_ id: UploadDestinationID, style: UploadSignInStyle) -> some View {
        let isPasted = style == .pastedToken
        return LabeledContent(id.label) {
            HStack(spacing: 8) {
                if account.isWorking {
                    ProgressView().controlSize(.small)
                }
                Text(account.statusText)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if account.isSignedIn {
                    Button(isPasted ? "接続を解除" : "ログアウト") { account.signOut() }
                        .disabled(account.isWorking)
                        .hoverRole(account.isWorking ? .inactive : .pressable)
                } else if isPasted {
                    // 許可証の作り方から貼るまでを、案内の窓で 1 つずつ進めてもらう
                    Button("\(id.label) に接続…") { UploadDestinations.destination(for: id)?.presentSetup() }
                        .hoverRole(account.isWorking ? .inactive : .pressable)
                } else {
                    Button("ログイン…") { account.signIn() }
                        .disabled(account.isWorking)
                        .hoverRole(account.isWorking ? .inactive : .pressable)
                }
            }
        }
    }

}

/// 選んでいる上げる先のログインの状態（設定に出す）
@MainActor
final class UploadAccountModel: ObservableObject {
    @Published private(set) var isSignedIn = false
    @Published private(set) var accountName: String?
    /// ログイン・ログアウトの途中なら、その知らせ
    @Published private(set) var workingText: LocalizedStringResource?
    private var destinationID: UploadDestinationID?
    private var refreshTask: Task<Void, Never>?

    /// 許可証を貼る保存先か（Gyazo）
    var usesPastedToken: Bool { destination?.signInStyle == .pastedToken }

    var isWorking: Bool { workingText != nil }

    var statusText: LocalizedStringResource {
        if let workingText { return workingText }
        guard isSignedIn else { return usesPastedToken ? "未接続" : "ログインしていません" }
        if usesPastedToken {
            return accountName.map { name -> LocalizedStringResource in "\(name) で接続中" } ?? "接続中"
        }
        return accountName.map { name -> LocalizedStringResource in "\(name) でログイン中" } ?? "ログイン中"
    }

    private var destination: UploadDestination? {
        destinationID.flatMap(UploadDestinations.destination(for:))
    }

    func refresh(for id: UploadDestinationID?) {
        refreshTask?.cancel()
        refreshTask = nil
        destinationID = id
        isSignedIn = destination?.isSignedIn ?? false
        accountName = nil
        guard isSignedIn, let destination else { return }
        refreshTask = Task {
            let name = try? await destination.accountName()
            guard !Task.isCancelled else { return }
            if destination.id == self.destinationID { self.accountName = name ?? nil }
        }
    }

    func signIn() {
        guard let destination else { return }
        workingText = "ログインしています…"
        Task {
            defer { workingText = nil }
            do {
                try await destination.signIn()
            } catch UploadError.cancelled {
                // やめたときは何も出さない
            } catch {
                AppAlert.inform(String(localized: "\(destination.id.label) にログインできませんでした"), detail: error.localizedDescription)
            }
            refresh(for: destinationID)
            // ほかの画面（Gyazo の案内の窓など）にも知らせる
            NotificationCenter.default.post(name: .uploadAccountDidChange, object: nil)
        }
    }

    func signOut() {
        guard let destination else { return }
        let message: LocalizedStringResource = usesPastedToken ? "接続を解除しています…" : "ログアウトしています…"
        workingText = message
        Task {
            await destination.signOut()
            workingText = nil
            refresh(for: destinationID)
            // ほかの画面（Gyazo の案内の窓など）にも知らせる
            NotificationCenter.default.post(name: .uploadAccountDidChange, object: nil)
        }
    }
}
