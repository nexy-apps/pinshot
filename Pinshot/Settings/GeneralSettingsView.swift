import ServiceManagement
import SwiftUI

/// 一般（言語・見た目・キャプチャ・録画・許可・起動・このアプリについて（版とアップデート））
struct GeneralSettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var loginItem: LoginItemModel
    @ObservedObject var permission: PermissionModel
    @ObservedObject var updates: AppUpdates
    @State private var language = InterfaceLanguage.setting.value

    var body: some View {
        SettingsPane {
            Section("言語") {
                OptionPicker(
                    "言語",
                    info: "Pinshot の表示言語です。「自動」では、Mac の優先言語（システム設定の「一般」→「言語と地域」の先頭）が日本語なら日本語、それ以外は English で表示されます。",
                    selection: $language
                )
                // macOS は起動したときに言語を決めるので、開き直すまでは変わらない。
                // 案内とボタンは、選んだ言語（開き直したときに出る言語）で出す（いまの画面の言語が読めない人が、自分の言語を選んだときにも読めるように）
                if Self.needsRelaunch(for: language) {
                    let next = InterfaceLanguage.next(for: language)
                    HStack(alignment: .firstTextBaseline) {
                        Label {
                            Text(verbatim: LocalizedStringResource("Pinshot を開き直すと、選んだ言語になります。").localized(in: next))
                        } icon: {
                            Image(systemName: "arrow.clockwise.circle.fill")
                        }
                        .font(.callout)
                        Spacer()
                        Button(LocalizedStringResource("開き直す").localized(in: next)) { AppRelaunch.relaunch() }
                            .hoverRole()
                    }
                }
            }
            .onChange(of: language) { _, newValue in
                InterfaceLanguage.setting.value = newValue
            }
            Section("表示") {
                OptionPicker("見た目", info: "ツールバー・メニュー・設定などの色です。「システム」なら、Mac のライト / ダークの設定に合わせます。", selection: $settings.appearance)
                .pickerStyle(.segmented)
            }
            Section("キャプチャ") {
                Picker(selection: $settings.detailedCaptureUI) {
                    Text(AppSettings.captureUILabel(detailed: false)).tag(false)
                    Text(AppSettings.captureUILabel(detailed: true)).tag(true)
                } label: {
                    SettingTitle("範囲を選ぶ画面", info: "シンプル：画面はそのままで、カーソルの横に座標を表示します。\n詳細：画面を暗くして、ルーペと十字線を表示します。1 ピクセル単位で合わせたいときに便利です。")
                }
                .pickerStyle(.segmented)
                Toggle("キャプチャ・録画後にクリップボードにもコピーする", isOn: $settings.copyAfterCapture)
            }
            Section("録画") {
                OptionPicker(
                    "文字の入力中のカーソルの円",
                    info: "録画でカーソルを強調しているときの、文字を打っている間の円です。\n常に表示：打っている間も、円を表示したままにします。\n隠す：打ち始めると円を隠し、マウスを動かすかクリックすると表示します。⌘ や ⌃ を押しながらのキーでは隠しません。",
                    selection: $settings.typingCircleMode
                )
                .pickerStyle(.segmented)
            }
            Section {
                PermissionRow(
                    title: "画面収録",
                    detail: "画面を撮るのに必要です。",
                    isGranted: permission.granted,
                    request: { permission.request() }
                )
                PermissionRow(
                    title: "アクセシビリティ",
                    detail: "メニューを開いたままショートカットで撮るのに使います。",
                    isGranted: permission.accessibilityGranted,
                    request: { permission.requestAccessibility() }
                )
                PermissionRow(
                    title: "マイク",
                    detail: "録画にマイクの音声（自分の声など）を含めるときに使います。",
                    isGranted: permission.microphoneGranted,
                    request: { permission.requestMicrophone() }
                )
            } header: {
                Text("許可")
            } footer: {
                if !permission.granted, permission.requested {
                    HStack {
                        SettingsNote("システム設定で Pinshot をオンにしたら、Pinshot を開き直してください。")
                        Spacer()
                        Button("Pinshot を開き直す") { AppRelaunch.relaunch() }
                            .controlSize(.small)
                            .hoverRole()
                    }
                }
            }
            Section("起動") {
                Toggle("ログイン時に Pinshot を起動する", isOn: Binding(
                    get: { loginItem.isEnabled },
                    set: { loginItem.set($0) }
                ))
                if let message = loginItem.errorMessage {
                    Text(message)
                        .font(.callout)
                        .foregroundStyle(.red)
                }
            }
            Section {
                LabeledContent("バージョン") {
                    HStack(spacing: 10) {
                        Text(Bundle.main.versionText)
                        // 更新の機能を使えるビルドだけ（公開鍵の入っていないビルドでは、版だけを出す）
                        if updates.isAvailable {
                            Button("アップデートを確認…") { updates.check() }
                                .disabled(!updates.canCheck)
                                .hoverRole()
                        }
                    }
                }
                if updates.isAvailable {
                    Toggle(isOn: Binding(
                        get: { updates.checksAutomatically },
                        set: { updates.setChecksAutomatically($0) }
                    )) {
                        SettingTitle(
                            "アップデートを自動で確認する",
                            info: "1 時間に 1 回、GitHub に新しいバージョンがないかを確認します。見つかると、メニューバーアイコンの右下に下向き矢印のバッジが付き、メニュー上部の「新しいバージョン … があります…」から更新できます（画面には割り込みません）。バッジは、アップデートをインストールするか「このバージョンはスキップ」を選ぶまで残ります。オフにしても、メニューの「アップデートを確認…」からいつでも確認できます。"
                        )
                    }
                }
                LabeledContent("使い方") {
                    Button("使い方を見る…") { WelcomeWindowController.shared.show() }
                        .hoverRole()
                }
            } header: {
                Text("Pinshot について")
            } footer: {
                if updates.isAvailable {
                    SettingsNote(Self.lastCheckNote(updates.lastCheckDate))
                } else {
                    SettingsNote("このビルドにはアップデート検証用の鍵が含まれていないため、アップデートの確認は利用できません。")
                }
            }
        }
        // 最後に確かめた日時・ログイン項目・言語設定を、開いたときとウィンドウ復帰時に聞き直す
        .onAppear { refreshExternalState() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            refreshExternalState()
        }
    }

    /// システム設定で変えられる項目（言語・ログイン項目・更新状態）を再同期する
    private func refreshExternalState() {
        let latestLanguage = InterfaceLanguage.setting.value
        if language != latestLanguage {
            language = latestLanguage
        }
        loginItem.refresh()
        updates.refresh()
    }

    /// 選んだ言語が、いま出ている言語と違うか（違えば、開き直すと切り替わる）
    private static func needsRelaunch(for language: AppLanguage) -> Bool {
        InterfaceLanguage.next(for: language) != InterfaceLanguage.current
    }

    /// 最後に確かめた日時の説明
    private static func lastCheckNote(_ date: Date?) -> LocalizedStringResource {
        guard let date else { return "アップデートはまだ確認していません。" }
        return "最後にアップデートを確認した日時：\(date.formatted(date: .abbreviated, time: .shortened))"
    }
}

/// 許可の 1 行（許可済みならチェック、まだならボタン）
private struct PermissionRow: View {
    let title: LocalizedStringResource
    let detail: LocalizedStringResource
    let isGranted: Bool
    let request: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            SettingTitle(title, info: detail)
            Spacer()
            if isGranted {
                Label(String(localized: PermissionText.status(true)), systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else {
                Button("許可する…", action: request)
                    .hoverRole()
            }
        }
    }
}

/// ログイン時に起動するかどうか（SMAppService）
@MainActor
final class LoginItemModel: ObservableObject {
    @Published private(set) var isEnabled = LoginItemModel.isEnabledNow
    @Published private(set) var errorMessage: String?

    /// いま、ログイン時に起動するようになっているか（システム設定で変えられることもあるので、使うたびに macOS に聞く）
    static var isEnabledNow: Bool { SMAppService.mainApp.status == .enabled }

    func refresh() {
        let current = Self.isEnabledNow
        if isEnabled != current {
            isEnabled = current
        }
    }

    func set(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "設定できませんでした：\(error.localizedDescription)")
        }
        isEnabled = Self.isEnabledNow
    }
}
