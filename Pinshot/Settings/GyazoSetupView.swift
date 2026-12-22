import AppKit
import Combine
import SwiftUI

/// Gyazo につなぐまでの案内の窓（3 つの手順を、上から順に進めてもらう）。
/// 利用者が自分の Gyazo にアプリを登録して、アクセストークンを作り、ここに貼る
/// （Pinshot の合言葉 client_secret は作らない・配らない）
@MainActor
final class GyazoSetupWindowController {
    static let shared = GyazoSetupWindowController()

    private var window: NSWindow?
    private var model: GyazoSetupModel?

    func show() {
        // 閉じていた窓を開き直すときは、前に開いたときの状態（打ちかけのトークン・使えなかった知らせ）を捨て、
        // つながっているかを取り直す（設定の「外す」で外したあとに開くと、手順から出す）
        if let window, !window.isVisible { model?.reset() }
        if window == nil {
            let model = GyazoSetupModel()
            model.close = { [weak self] in self?.window?.close() }
            let hosting = NSHostingController(rootView: GyazoSetupView(model: model))
            hosting.sizingOptions = [.preferredContentSize]
            let window = NSWindow(contentViewController: hosting)
            window.styleMask = [.titled, .closable]
            window.title = String(localized: "Gyazo に接続")
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
            self.model = model
        }
        if let window { DockIcon.present(window) }
    }
}

/// 案内の状態
@MainActor
final class GyazoSetupModel: ObservableObject {
    /// 貼った文字列
    @Published var tokenText = ""
    /// 確かめている途中か
    @Published private(set) var isChecking = false
    /// つながったアカウントの名前（つながったら、名前が分からなくても空文字）
    @Published private(set) var connectedName: String?
    /// 確かめて使えなかったときの知らせ
    @Published private(set) var errorText: LocalizedStringResource?
    /// 直前にコピーしたことを知らせる（「コピーしました」）
    @Published private(set) var copiedValue: String?

    var close: () -> Void = {}

    /// 登録するときに入れる値（コピーして、Gyazo の欄に貼ってもらう）
    static let appName = "Pinshot"
    static let callbackURL = "http://localhost"

    private var destination: UploadDestination? { UploadDestinations.destination(for: .gyazo) }
    private var accountObserver: AnyCancellable?
    private var copyTask: Task<Void, Never>?
    private var connectTask: Task<Void, Never>?
    private var nameTask: Task<Void, Never>?

    init() {
        syncConnection()
        // 設定の「外す」など、ほかの所でつないだ・外したら、出している中身も合わせる
        accountObserver = NotificationCenter.default.publisher(for: .uploadAccountDidChange)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.syncConnection() }
    }

    /// 開き直したとき、前の状態を捨てる（打ちかけのトークン・使えなかった知らせ・コピーの知らせ）
    func reset() {
        tokenText = ""
        errorText = nil
        copiedValue = nil
        syncConnection()
    }

    /// つながっているかを、上げる先から取り直す
    private func syncConnection() {
        let signedIn = destination?.isSignedIn == true
        if signedIn, connectedName == nil {
            connectedName = ""
            nameTask?.cancel()
            nameTask = Task { await loadName() }
        } else if !signedIn {
            nameTask?.cancel()
            nameTask = nil
            if connectedName != nil { connectedName = nil }
        }
    }

    var canConnect: Bool {
        !tokenText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isChecking
    }

    // MARK: - 手順のボタン

    func openNewApplicationPage() {
        NSWorkspace.shared.open(GyazoDestination.newApplicationURL)
    }

    func openApplicationsPage() {
        NSWorkspace.shared.open(GyazoDestination.applicationsURL)
    }

    func copy(_ value: String) {
        NSPasteboard.copyString(value)
        copiedValue = value
        copyTask?.cancel()
        copyTask = Task {
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            if copiedValue == value { copiedValue = nil }
        }
    }

    // MARK: - つなぐ

    /// コピーしてきたトークンを貼って、そのままつなぐ（押したときだけクリップボードを読む）
    func pasteAndConnect() {
        let text = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard UploadRules.looksLikeAccessToken(text) else {
            errorText = "クリップボードに有効なトークンが見つかりませんでした。手順 2 で「Generate」をクリックして表示された文字列をコピーしてから、もう一度お試しください。"
            return
        }
        tokenText = text
        connect()
    }

    func connect() {
        guard let destination, canConnect else { return }
        isChecking = true
        errorText = nil
        let token = tokenText
        connectTask?.cancel()
        connectTask = Task {
            defer {
                if !Task.isCancelled { isChecking = false }
            }
            do {
                try await destination.useToken(token)
                guard !Task.isCancelled else { return }
                tokenText = ""
                connectedName = ""
                await loadName()
                guard !Task.isCancelled else { return }
                NotificationCenter.default.post(name: .uploadAccountDidChange, object: nil)
            } catch {
                guard !Task.isCancelled else { return }
                errorText = "このトークンでは接続できませんでした。手順 2 で作成した文字列をそのまま貼り付けてください。"
            }
        }
    }

    func disconnect() {
        connectTask?.cancel()
        connectTask = nil
        nameTask?.cancel()
        nameTask = nil
        isChecking = false
        guard let destination else { return }
        Task {
            await destination.signOut()
            connectedName = nil
            NotificationCenter.default.post(name: .uploadAccountDidChange, object: nil)
        }
    }

    private func loadName() async {
        let name = try? await destination?.accountName()
        guard !Task.isCancelled else { return }
        if connectedName != nil { connectedName = (name ?? nil) ?? "" }
    }
}

extension Notification.Name {
    /// 上げる先にログインした・ログアウトした（設定の表示を直す）
    static let uploadAccountDidChange = Notification.Name("Pinshot.uploadAccountDidChange")
}

/// 案内の中身
struct GyazoSetupView: View {
    @ObservedObject var model: GyazoSetupModel

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let name = model.connectedName {
                connected(name)
            } else {
                header
                step(1, "Gyazo にアプリを登録する") {
                    Text("下のボタンから Gyazo の登録ページを開きます（未ログインの場合はログインしてください）。「名前」と「Callback URL」の欄に次の値を貼り付けて登録します。")
                        .fixedSize(horizontal: false, vertical: true)
                    valueRow("名前", GyazoSetupModel.appName)
                    valueRow("Callback URL", GyazoSetupModel.callbackURL, note: "使用しませんが、入力しないと登録できません")
                    Button("登録ページを開く") { model.openNewApplicationPage() }
                        .buttonStyle(.borderedProminent)
                        .hoverRole()
                }
                step(2, "アクセストークンを作成してコピーする") {
                    Text("登録したアプリのページで「Generate」（アクセストークンの生成）をクリックし、表示された文字列をコピーします。ページを閉じてしまった場合は、アプリの一覧から開き直せます。")
                        .fixedSize(horizontal: false, vertical: true)
                    Button("アプリの一覧を開く") { model.openApplicationsPage() }
                        .hoverRole()
                }
                step(3, "Pinshot に貼り付けて接続する") {
                    Text("コピーしたら、下の「貼り付けて接続」をクリックします（入力欄に貼り付けて「接続」をクリックしてもかまいません）。")
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        Button("貼り付けて接続") { model.pasteAndConnect() }
                            .buttonStyle(.borderedProminent)
                            .disabled(model.isChecking)
                            .hoverRole(model.isChecking ? .inactive : .pressable)
                        SecureField("アクセストークン", text: $model.tokenText)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit { model.connect() }
                    }
                    if let error = model.errorText {
                        Label {
                            Text(error)
                        } icon: {
                            Image(systemName: "exclamationmark.triangle.fill")
                        }
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack {
                        if model.isChecking {
                            ProgressView().controlSize(.small)
                            Text("確認しています…").foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("接続") { model.connect() }
                            .disabled(!model.canConnect)
                            .hoverRole(model.canConnect ? .pressable : .inactive)
                    }
                }
                footer
            }
        }
        .padding(22)
        .frame(width: 460)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Gyazo に接続")
                .font(.title2.bold())
            Text("ご自身の Gyazo アカウントに Pinshot 用のアプリを登録して接続します。3 つの手順で数分で完了します。")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var footer: some View {
        SettingsNote("アプリはご自身の Gyazo アカウントに登録されます。トークンはこの Mac のキーチェーンにのみ保存され、外部には送信されません。連携を解除するときは、Gyazo 側でも登録したアプリを削除してください。")
    }

    /// 番号付きの手順
    private func step<Content: View>(_ number: Int, _ title: LocalizedStringResource, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(verbatim: "\(number)")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Color.accentColor))
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.headline)
                content()
            }
        }
    }

    /// 登録の欄に貼る値と、コピーのボタン
    private func valueRow(_ label: LocalizedStringResource, _ value: String, note: LocalizedStringResource? = nil) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .foregroundStyle(.secondary)
                .frame(width: 92, alignment: .leading)
            Text(value)
                .font(.body.monospaced())
                .textSelection(.enabled)
            Spacer()
            Button(model.copiedValue == value ? "コピーしました" : "コピー") { model.copy(value) }
                .controlSize(.small)
                .hoverRole()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.05)))
        .help(note.map { Text($0) } ?? Text(verbatim: ""))
    }

    /// つながったとき
    private func connected(_ name: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Label {
                name.isEmpty ? Text("Gyazo に接続しました") : Text("Gyazo（\(name)）に接続しました")
            } icon: {
                Image(systemName: "checkmark.circle.fill")
            }
            .font(.title3.bold())
            .foregroundStyle(.green)
            Text("浮かせた画像で ⌘U を押すか、右クリックメニューの「アップロードしてリンクをコピー」を選ぶと、Gyazo にアップロードしてリンクをコピーします。")
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("接続を解除") { model.disconnect() }
                    .hoverRole()
                Spacer()
                Button("閉じる") { model.close() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .hoverRole()
            }
        }
    }
}
