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

    /// 中継の URL（Info.plist の NexyFeedbackEndpoint）。空のビルドでは、メニューに項目を出さない
    static var endpoint: URL? {
        guard let text = Bundle.main.object(forInfoDictionaryKey: "NexyFeedbackEndpoint") as? String,
              !text.trimmingCharacters(in: .whitespaces).isEmpty
        else { return nil }
        return URL(string: text)
    }

    /// フォームを開く（すでに開いていれば前に出し、付ける情報をいまの値に替える）
    static func show() {
        guard let endpoint else { return }
        let rows = FeedbackContext.rows(settings: settings(), usage: usage())
        FeedbackForm.show(
            appID: appID,
            appName: "Pinshot",
            endpoint: endpoint,
            settings: rows.map { FeedbackSetting(name: $0.name, value: $0.value) }
        )
    }

    // MARK: - 設定

    /// 設定の画面と同じ言葉で並べる（タブの順・画面の上からの順。履歴の「一覧の表示」は、大事さが低いので最後）
    private static func settings() -> [FeedbackContext.Setting] {
        let settings = AppSettings.shared
        typealias Defaults = AppSettings.Defaults
        typealias Setting = FeedbackContext.Setting
        let onOff = FeedbackContext.onOff
        let permission = FeedbackContext.permission

        // 選択肢の設定（いまの値と初期値を、画面に出る言葉にして比べる）
        func option(_ name: String, _ value: String, _ initial: String) -> Setting {
            Setting(name: name, value: value, initial: initial)
        }
        func toggle(_ name: String, _ value: Bool, _ initial: Bool) -> Setting {
            Setting(name: name, value: onOff(value), initial: onOff(initial))
        }

        return [
            // いつも送る（撮れない・ショートカットが効かない・音が入らない、の多くは許可で決まる。範囲を選ぶ画面は、撮るときの画面がまるごと変わる）
            Setting(name: "一般：画面収録の許可", value: permission(ScreenPermission.isGranted), initial: permission(true), always: true),
            Setting(name: "一般：アクセシビリティの許可", value: permission(AccessibilityPermission.isGranted), initial: permission(true), always: true),
            Setting(name: "一般：マイクの許可", value: permission(MicrophonePermission.isGranted), initial: permission(true), always: true),
            Setting(name: "一般：範囲を選ぶ画面", value: captureUI(settings.detailedCaptureUI),
                    initial: captureUI(Defaults.detailedCaptureUI), always: true),

            // 一般
            option("一般：見た目", settings.appearance.label, Defaults.appearance.label),
            toggle("一般：撮ったら（録画は止めたら）、クリップボードにもコピーする", settings.copyAfterCapture, Defaults.copyAfterCapture),
            toggle("一般：ログイン時に Pinshot を起動する", LoginItemModel.isEnabledNow, false),
            // 画像
            toggle("画像：常に最前面に表示する", settings.alwaysOnTop, Defaults.alwaysOnTop),
            Setting(name: "画像：浮かせたときの不透明度", value: settings.defaultOpacity.percentText,
                    initial: Defaults.defaultOpacity.percentText),
            option("画像：閉じるボタンと操作バーの出し方", settings.closeButtonMode.label, Defaults.closeButtonMode.label),
            toggle("画像：画像の下に操作バーを出す", settings.showsQuickActions, Defaults.showsQuickActions),
            toggle("画像：終了・再起動のあとも、浮かせていた画像を戻す", settings.restorePins, Defaults.restorePins),
            toggle("画像：読み取った文字の吹き出しを、外を押したら閉じる",
                   settings.textPopoverClosesOnOutsideClick, Defaults.textPopoverClosesOnOutsideClick),
            toggle("画像：書き込みに影を付ける", settings.annotationShadow, Defaults.annotationShadow),
            // 保存（保存先は、フォルダの場所を送らず、初期設定から変えたかだけ）
            option("保存：保存の仕方", settings.saveMode.label, Defaults.saveMode.label),
            Setting(name: "保存：保存先", value: saveFolder(settings.saveFolder), initial: saveFolder(AppSettings.defaultSaveFolder)),
            toggle("保存：種類ごとにフォルダを分ける（画像・GIF・動画）", settings.separatesSaveFoldersByKind, Defaults.separatesSaveFoldersByKind),
            toggle("保存：月ごとにフォルダを分ける", settings.separatesSaveFoldersByMonth, Defaults.separatesSaveFoldersByMonth),
            // 共有（アカウントの名前は送らず、つないでいるかだけ）
            Setting(name: "共有：上げる先", value: destination(settings.uploadDestination), initial: destination(nil)),
            option("共有：クリップボードに入れる形", settings.shareLinkFormat.label, Defaults.shareLinkFormat.label),
            toggle("共有：撮ったら自動で上げる", settings.autoUploadCaptures, Defaults.autoUploadCaptures),
            toggle("共有：上げ終えたら通知する", settings.notifiesUploads, Defaults.notifiesUploads),
            // 履歴（残し方）
            toggle("履歴：撮った画像を残す", settings.historyEnabled, Defaults.historyEnabled),
            option("履歴：撮った画像を残す期間", settings.historyPeriod.label, Defaults.historyPeriod.label),
            option("履歴：撮った画像を残す数", settings.historyLimit.label, Defaults.historyLimit.label),
            toggle("履歴：読み取った文字を残す", settings.textHistoryEnabled, Defaults.textHistoryEnabled),
            option("履歴：読み取った文字を残す期間", settings.textHistoryPeriod.label, Defaults.historyPeriod.label),
            option("履歴：読み取った文字を残す数", settings.textHistoryLimit.label, Defaults.historyLimit.label),
            option("履歴：録画を残す期間", settings.recordingPeriod.label, Defaults.recordingPeriod.label),
            option("履歴：録画を残す数", settings.recordingLimit.label, Defaults.recordingLimit.label),
            option("履歴：録画の容量", settings.recordingSizeLimit.label, Defaults.recordingSizeLimit.label),
            // 録画の音（設定の画面ではなく、メニューと範囲を選ぶ画面のバーで選ぶ）
            option("メニュー：録画の音", settings.recordingAudio.label, Defaults.recordingAudio.label),
            // 履歴（一覧の表示）
            option("履歴：一覧の表示（撮った画像）", settings.historyLayout.label, Defaults.historyLayout.label),
            option("履歴：一覧の表示（読み取った文字）", settings.textHistoryLayout.label, Defaults.textHistoryLayout.label),
            option("履歴：一覧の表示（録画）", settings.recordingHistoryLayout.label, Defaults.recordingHistoryLayout.label),
            option("履歴：一覧の表示（上げたもの）", settings.uploadHistoryLayout.label, Defaults.uploadHistoryLayout.label),
        ]
    }

    /// 範囲を選ぶ画面の言葉（設定の画面の「シンプル」「くわしく」）
    private static func captureUI(_ detailed: Bool) -> String {
        detailed ? "くわしく" : "シンプル"
    }

    /// 保存先の言葉。初期設定のフォルダだけ場所を書き、ほかは場所を送らない
    private static func saveFolder(_ folder: URL) -> String {
        folder.standardizedFileURL == AppSettings.defaultSaveFolder.standardizedFileURL
            ? "~/Pictures/Pinshot"
            : "ほかのフォルダ"
    }

    /// 上げる先の言葉（選んでいれば、つないでいるかも添える）
    private static func destination(_ id: UploadDestinationID?) -> String {
        guard let id else { return "なし" }
        let signedIn = UploadDestinations.destination(for: id)?.isSignedIn ?? false
        return "\(id.label)・\(signedIn ? "つながっている" : "つながっていない")"
    }

    // MARK: - 使っている様子

    private static func usage() -> [FeedbackContext.Row] {
        let settings = AppSettings.shared
        let count = FeedbackContext.count
        let history = [
            "撮った画像 \(count(CaptureHistory.shared.entries.count, "枚"))",
            "読み取った文字 \(count(TextHistory.shared.entries.count, "件"))",
            "録画 \(count(RecordingStore.shared.count, "本"))",
            "上げたもの \(count(UploadHistory.shared.entries.count, "件"))",
        ]
        let changedShortcuts = ShortcutAction.allCases.filter { settings.shortcut(for: $0) != $0.defaultShortcut }
        let unavailable = ShortcutAction.allCases.filter { settings.unavailableShortcuts.contains($0) }
        return [
            FeedbackContext.Row(name: "画面", value: FeedbackContext.screens(scales: NSScreen.screens.map { Double($0.backingScaleFactor) })),
            FeedbackContext.Row(name: "浮かせている画像の数", value: count(PinManager.shared.pinCount, "枚")),
            FeedbackContext.Row(name: "履歴の数", value: history.joined(separator: "・")),
            FeedbackContext.Row(name: "ショートカット", value: FeedbackContext.shortcuts(
                changedCount: changedShortcuts.count,
                unavailable: unavailable.map(\.label)
            )),
        ]
    }
}
