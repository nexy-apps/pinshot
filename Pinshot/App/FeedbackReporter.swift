import AppKit
import FeedbackKit

/// 「不具合の報告・改善の依頼…」のフォームを開く（フォームの画面と送る処理は FeedbackKit が持つ）。
///
/// 自動で付ける情報の決まりは共通のノート「不具合・改善の依頼の窓口（仕様）」の 15 の節。
/// 個人の情報になりうるもの（保存先のフォルダの場所・アカウント名・撮った画像や読み取った文字・ウィンドウの名前）は付けない
@MainActor
enum FeedbackReporter {
    /// 中継に送るときのアプリの ID。開発のビルド（app.nexy.Pinshot.dev）でも本番の ID を渡す（部品の決まり）
    static let appID = "app.nexy.Pinshot"

    /// 中継の URL（Info.plist の NexyFeedbackEndpoint。project.yml の PINSHOT_FEEDBACK_ENDPOINT）。
    /// 空のビルドでは nil になり、メニューに「不具合の報告・改善の依頼…」を出さない
    static var endpoint: URL? {
        guard let text = Bundle.main.object(forInfoDictionaryKey: "NexyFeedbackEndpoint") as? String,
              !text.trimmingCharacters(in: .whitespaces).isEmpty
        else { return nil }
        return URL(string: text)
    }

    /// フォームを開く（すでに開いていれば前に出し、付ける情報をいまの値に替える）
    static func show() {
        guard let endpoint else { return }
        let rows = FeedbackContext.rows(always: always(), usage: usage(), settings: settings())
        FeedbackForm.show(
            appID: appID,
            appName: "Pinshot",
            endpoint: endpoint,
            settings: rows.map { FeedbackSetting(name: $0.name, value: $0.value) }
        )
    }

    // MARK: - いつも送るもの

    /// 撮れない・ショートカットが効かない・音が入らない、の多くは許可で決まる。範囲を選ぶ画面は、撮るときの画面がまるごと変わる
    private static func always() -> [FeedbackContext.Row] {
        [
            .init(name: "一般：画面収録の許可", value: PermissionText.status(ScreenPermission.isGranted).japanese),
            .init(name: "一般：アクセシビリティの許可", value: PermissionText.status(AccessibilityPermission.isGranted).japanese),
            .init(name: "一般：マイクの許可", value: PermissionText.status(MicrophonePermission.isGranted).japanese),
            .init(name: "一般：範囲を選ぶ画面", value: AppSettings.captureUILabel(detailed: AppSettings.shared.detailedCaptureUI).japanese),
        ]
    }

    // MARK: - 初期値から変えたときだけ送る設定

    /// 設定の画面と同じ言葉で並べる（タブの順・画面の上からの順。履歴の「一覧の表示」は、大事さが低いので最後）。
    /// 画面の言語によらず、訳す前の日本語で送る（選択肢の名前は `japanese`。Pin シリーズの決まり 16 の節）
    private static func settings() -> [FeedbackContext.Setting] {
        let settings = AppSettings.shared
        typealias Defaults = AppSettings.Defaults
        typealias Setting = FeedbackContext.Setting

        return [
            // 一般（言語は、選んだ言語。画面の言語によらず、訳す前の日本語で送る）
            Setting("一般：言語", InterfaceLanguage.setting.value.label.japanese, AppLanguage.automatic.label.japanese),
            Setting("一般：見た目", settings.appearance.label.japanese, Defaults.appearance.label.japanese),
            Setting("一般：キャプチャ・録画後にクリップボードにもコピーする", settings.copyAfterCapture, Defaults.copyAfterCapture),
            Setting("一般：文字の入力中のカーソルの円", settings.typingCircleMode.label.japanese, Defaults.typingCircleMode.label.japanese),
            Setting("一般：ログイン時に Pinshot を起動する", LoginItemModel.isEnabledNow, false),
            // 画像
            Setting("画像：常に最前面に表示する", settings.alwaysOnTop, Defaults.alwaysOnTop),
            Setting("画像：浮かせたときの不透明度", settings.defaultOpacity.percentText, Defaults.defaultOpacity.percentText),
            Setting("画像：閉じるボタンと操作バーの表示タイミング", settings.closeButtonMode.label.japanese, Defaults.closeButtonMode.label.japanese),
            Setting("画像：画像の下に操作バーを出す", settings.showsQuickActions, Defaults.showsQuickActions),
            Setting("画像：終了・再起動のあとも、浮かせていた画像を戻す", settings.restorePins, Defaults.restorePins),
            Setting("画像：読み取った文字の吹き出しは、外をクリックしたら閉じる",
                    settings.textPopoverClosesOnOutsideClick, Defaults.textPopoverClosesOnOutsideClick),
            Setting("画像：書き込みに影を付ける", settings.annotationShadow, Defaults.annotationShadow),
            // 保存（保存先は、フォルダの場所を送らず、初期設定から変えたかだけ）
            Setting("保存：保存方法", settings.saveMode.label.japanese, Defaults.saveMode.label.japanese),
            Setting("保存：保存先", saveFolder(settings.saveFolder), saveFolder(AppSettings.defaultSaveFolder)),
            Setting("保存：種類ごとにフォルダを分ける（Images・GIF・Videos）", settings.separatesSaveFoldersByKind, Defaults.separatesSaveFoldersByKind),
            Setting("保存：月ごとにフォルダを分ける", settings.separatesSaveFoldersByMonth, Defaults.separatesSaveFoldersByMonth),
            // 共有（アカウントの名前は送らず、つないでいるかだけ）
            Setting("共有：アップロード先", destination(settings.uploadDestination), destination(nil)),
            Setting("共有：コピーするリンクの形式", settings.shareLinkFormat.label.japanese, Defaults.shareLinkFormat.label.japanese),
            Setting("共有：撮ったら自動でアップロードする", settings.autoUploadCaptures, Defaults.autoUploadCaptures),
            Setting("共有：アップロード完了時に通知する", settings.notifiesUploads, Defaults.notifiesUploads),
            // 履歴（残し方）
            Setting("履歴：撮った画像を残す", settings.historyEnabled, Defaults.historyEnabled),
            Setting("履歴：撮った画像を残す期間", settings.historyPeriod.label.japanese, Defaults.historyPeriod.label.japanese),
            Setting("履歴：撮った画像を残す数", settings.historyLimit.label.japanese, Defaults.historyLimit.label.japanese),
            Setting("履歴：読み取った文字を残す", settings.textHistoryEnabled, Defaults.textHistoryEnabled),
            Setting("履歴：読み取った文字を残す期間", settings.textHistoryPeriod.label.japanese, Defaults.historyPeriod.label.japanese),
            Setting("履歴：読み取った文字を残す数", settings.textHistoryLimit.label.japanese, Defaults.historyLimit.label.japanese),
            Setting("履歴：録画を残す期間", settings.recordingPeriod.label.japanese, Defaults.recordingPeriod.label.japanese),
            Setting("履歴：録画を残す数", settings.recordingLimit.label.japanese, Defaults.recordingLimit.label.japanese),
            Setting("履歴：録画の容量", settings.recordingSizeLimit.label.japanese, Defaults.recordingSizeLimit.label.japanese),
            // 録画の音・カーソルの強調（設定の画面ではなく、メニューと範囲を選ぶ画面のバーで選ぶ）
            Setting("メニュー：録画の音", settings.recordingAudio.label.japanese, Defaults.recordingAudio.label.japanese),
            Setting("メニュー：カーソルの強調", cursorHighlight(settings.cursorHighlightStyle), cursorHighlight(nil)),
            // 履歴（一覧の表示）
            Setting("履歴：一覧の表示（撮った画像）", settings.historyLayout.label.japanese, Defaults.historyLayout.label.japanese),
            Setting("履歴：一覧の表示（読み取った文字）", settings.textHistoryLayout.label.japanese, Defaults.textHistoryLayout.label.japanese),
            Setting("履歴：一覧の表示（録画）", settings.recordingHistoryLayout.label.japanese, Defaults.recordingHistoryLayout.label.japanese),
            Setting("履歴：一覧の表示（アップロード履歴）", settings.uploadHistoryLayout.label.japanese, Defaults.uploadHistoryLayout.label.japanese),
        ]
    }

    /// 保存先の言葉。初期設定のフォルダだけ場所を書き、ほかは場所を送らない
    private static func saveFolder(_ folder: URL) -> String {
        let initial = AppSettings.defaultSaveFolder
        return folder.standardizedFileURL == initial.standardizedFileURL ? SaveLocation.displayPath(initial) : "ほかのフォルダ"
    }

    /// カーソルの強調の言葉（オンなら、色と大きさも 1 行にまとめる）
    private static func cursorHighlight(_ style: CursorHighlightStyle?) -> String {
        guard let style else { return "オフ" }
        return "オン（\(style.color.label.japanese)・\(style.size.label.japanese)）"
    }

    /// 上げる先の言葉（選んでいれば、つないでいるかも添える）
    private static func destination(_ id: UploadDestinationID?) -> String {
        guard let id else { return "なし" }
        let signedIn = UploadDestinations.destination(for: id)?.isSignedIn ?? false
        return "\(id.label)・\(signedIn ? "接続中" : "未接続")"
    }

    // MARK: - 使っている様子

    private static func usage() -> [FeedbackContext.Row] {
        let settings = AppSettings.shared
        // 撮った画像・読み取った文字・録画は設定の「履歴」と同じ形式（数と容量、なければ「なし」）、上げたものは件数のみ
        let history = [
            "撮った画像 \(CaptureHistory.shared.summaryText.japanese)",
            "読み取った文字 \(TextHistory.shared.summaryText.japanese)",
            "録画 \(RecordingStore.shared.summaryText.japanese)",
            "アップロード履歴 \(UploadHistory.shared.entries.count) 件",
        ]
        let changedShortcuts = ShortcutAction.allCases.filter { settings.shortcut(for: $0) != $0.defaultShortcut }
        let unavailable = ShortcutAction.allCases.filter { ShortcutRuntimeState.shared.unavailableShortcuts.contains($0) }
        return [
            .init(name: "画面", value: FeedbackContext.screens(scales: NSScreen.screens.map { Double($0.backingScaleFactor) })),
            .init(name: "浮かせている画像の数", value: "\(PinManager.shared.pinCount) 枚"),
            .init(name: "履歴", value: history.joined(separator: "、")),
            .init(name: "ショートカット", value: FeedbackContext.shortcuts(
                changedCount: changedShortcuts.count,
                unavailable: unavailable.map(\.label.japanese)
            )),
        ]
    }
}
