# コードの構成

```
Pinshot/
├── App/            起動と、アプリ全体に関わるもの
│   ├── AppDelegate           起動・グローバルショートカットの登録・更新の仕組みを始める・起動の記録（版と許可）
│   ├── AppActions            操作の入口（撮る・録る・浮かせる・履歴を開くなど）。ショートカットとメニューバーのメニューは、どちらもここを呼ぶ
│   ├── HotKey・ShortcutKeyTap  グローバルショートカット（Carbon）と、メニューを開いている間もショートカットを受けるキーの見張り
│   ├── StatusMenuController  メニューバーのアイコン（録画中・アップロード中・新しい版があるときで変える）とメニュー
│   ├── MenuBarIcon           メニューバーのカメラのアイコンと、新しい版があるときの印入りのもの（右下に下向きの矢印の丸。1 色）
│   ├── AppUpdates            更新の状態（使えるか・自動で確かめるか・知らせる新しい版）。更新そのものは AppUpdateService（アプリでは SparkleUpdater）が受け持つ（テストあり）
│   ├── SparkleUpdater        更新（Sparkle）。新しい版を確かめる・知らせる・入れ替える。Sparkle を読み込むのは、このファイルだけ
│   ├── FeedbackReporter      「不具合の報告・改善の依頼…」のフォームを開く（フォームと送る処理は Pin シリーズ共通の部品 FeedbackKit）。付ける設定・使っている様子を集める。中継の URL は Info.plist の NexyFeedbackEndpoint（project.yml の PINSHOT_FEEDBACK_ENDPOINT。開発のビルドは手元の中継）
│   ├── DockIcon              設定・履歴などのウィンドウ（と Sparkle の更新の画面）を開いている間だけ、Dock にアイコンを出す
│   ├── AppInfo               記録（Logger の subsystem）と、版・表示表記（versionText）・ビルド番号の読み出し
│   ├── AppRelaunch           開き直す（言語を変えたとき・画面収録を許可したあと）。新しい Pinshot は、前の Pinshot が浮かせている画像を保存して終わるのを待ってから動き始める
│   ├── InterfaceLanguage     画面の言語を起動したときに決める（自動なら、Mac のいちばん上の言語が日本語なら日本語、ほかは英語）
│   ├── AppLanguage           画面の言語の設定（自動・日本語・English。アプリの設定の AppleLanguages に書く）と、画面に出す言語の決め方（テストあり）
│   └── AppSupport            メインメニュー・アプリのアイコン・⌘Q の扱い
├── Screenshot/     画面の撮影（ScreenCaptureKit）と範囲の選択
│   ├── CaptureController     撮る流れ（選ぶ → タイマー → 浮かせる）
│   ├── ScreenCapturer・WindowList  画面・ウィンドウを撮る、画面に出ているウィンドウの一覧
│   ├── CaptureTypes          モード・撮るもの・撮った画面などの型
│   ├── CaptureShield         ショートカットを押した瞬間に画面にかぶせる透明なウィンドウ（そのまま範囲を選ぶ画面になる）
│   ├── SelectionController   範囲を選ぶ画面（画面ごとのウィンドウ・モードの切り替え）
│   ├── SelectionView(+Drawing)  選ぶ操作（マウス）と、範囲・ルーペ・座標の描画
│   ├── CaptureModeBar・CountdownPanel  モード・録画の音・カーソルの強調・タイマーを選ぶバー（SwiftUI。バーのどの選択肢を開いているかは CaptureBarMenus が持ち、SelectionController が出し入れする）、タイマーの秒読み
│   ├── CursorHighlightMenu   バーの「カーソル」の選択肢（オン・オフ・色・大きさ）
│   └── CaptureCursors        キャプチャ中のカーソル
├── Recording/      画面の録画
│   ├── RecordingRules        録画の決まり（大きさを偶数に・座標・時間の表示・ファイル名・GIF のコマ数と大きさ・古い録画の整理・録画の音の選択肢 RecordingAudio。テストあり）
│   ├── ScreenRecorder        画面（と Mac の音・マイクの音）を受け取って MP4 に書く（ScreenCaptureKit の SCStream → AVAssetWriter。両方の音のときは、止めたあとに AudioMixdown で 1 本に混ぜる）
│   ├── RecordingController   録画を始める・止める入口（赤い点線の枠・操作パネル・上限）
│   ├── RecordingStore        アプリの中に残す録画（期間・数・容量の上限で古いものを削除・本数と容量・履歴のウィンドウの「録画」に並べる一覧）
│   ├── RecordingActions      録画のファイルへの操作（コピー・MP4 / GIF で保存・大きさと長さ・履歴から浮かせる。録画の窓と録画の一覧で同じものを使う）
│   ├── RecordingPlayer・RecordingPlayerView  録画を浮かせてくり返し再生する窓（見た目は浮かせた画像にそろえる：左上の外の ×・下の 2 行の操作バーと左端の ✙。1 行目は再生・一時停止・位置のつまみ・音を出す / 消す、2 行目はコピー（MP4 | GIF）・保存（MP4 | GIF）・GIF にして上げてリンクをコピー・Finder で表示・履歴（録画の一覧でこの録画を選ぶ））と操作バーの UI
│   ├── MicrophoneCapture     マイクの音を受け取る（AVCaptureSession。時刻を画面のコマと同じホストの時計に直す）
│   ├── AudioMixdown          Mac の音とマイクの 2 本の音を 1 本に混ぜて書き直す（映像はそのまま。テストあり）
│   ├── GIFExporter           録画から GIF を作る（テストあり）
│   ├── CursorHighlight       カーソルの強調の決まり（色・大きさ・文字の入力中の円と、円と波紋をいつどこに出すかの計算。テストあり）
│   ├── CursorHighlightOverlay  録画する範囲に重ねる透明な窓に、カーソルの円とクリックの波紋を描く（録画から除かないので、そのまま写る。読むのはカーソルの場所と、クリック・キーの回数だけ）
│   └── CaptureOutline        録画している範囲の外側の赤い点線の枠（録画には写らない）
├── Pin/            最前面に浮かぶウィンドウと、画像の表示・操作
│   ├── PinManager            浮かせている画像の一覧（閉じた画像を戻す・すべて閉じる・終了後も戻すための保存と復元 など）
│   ├── SavedPin・PinSessionStore  終了・再起動のあとも戻す状態（1 枚ずつ読む・形の番号。テストあり）と、その保存先（~/Library/Application Support/Pinshot/Pins に PNG と session.json。読めないところがあれば unreadable-日時 のフォルダに残す）
│   ├── PinController(+◯◯)    画像 1 枚ぶんの操作（拡大縮小・不透明度・編集モード）。+Export はコピー・保存、+Menu は右クリックメニュー
│   ├── PinPanel・PinAppearance  画像のウィンドウ、画像の不透明度と拡大率（操作バーとツールバーで同じ値を見る）
│   ├── PinToolbarController  編集ツールバーのウィンドウ（出す・置く場所・つまみで動かす）
│   ├── PinCanvasView(+◯◯)    画像と書き込みの表示と操作。役割ごとにファイルを分けている
│   │                         （+Cursor・+Mouse・+Keyboard・+Selection・+History・+Text・+TextRecognition・+TextMark・+Outside）
│   ├── PinAccessory          部品を画像の外に出す子ウィンドウ（閉じるボタンと操作バーはいつも。ほかは画像が小さくて中に入らないとき）
│   ├── PinBackdropView       画像のまわりの背景（余白・影）
│   ├── QuickActionBar・PinCloseButton・ViewControls  画像の下の操作バー（編集中はツールバーの上のバーとしても使う）と選んだ書き込みのバー、左上の外の閉じるボタン、不透明度と拡大率
│   ├── HUDView               「コピーしました」などのお知らせ
│   ├── TextScanOverlay・RecognizedTextPopover  文字を読み取っている間・読み取ったあとの見た目と、読み取った文字の吹き出し（直してコピーし直せる）
│   └── ResizeEdges           端のドラッグで大きさを変える計算（テストあり）
├── Upload/         アップロードして共有リンク（いまは Gyazo。ほかの保存先を足せるように分けてある）
│   ├── UploadTypes・UploadRules  保存先の種類・できること・上げたファイル・共有リンク・コピーする形・失敗の知らせ、コピーする文・ファイル名・トークンらしさ・multipart の本文（テストあり）
│   ├── UploadDestination     保存先の protocol（上げる・共有リンク・消す・ログアウト）と、使える保存先の一覧
│   ├── UploadCenter          どの保存先でも同じ流れ（アップロード → リンク → コピー → 履歴 → 通知・進捗・自動アップロード）と、録画を GIF にしてアップロードする流れ（大きすぎたら小さく作り直す）
│   ├── UploadHistoryEntry・UploadHistory  アップロード履歴の 1 件と決まり（テストあり）、その保存（~/Library/Application Support/Pinshot/Uploads に一覧の JSON と縮小画像。新しい 1000 件まで）
│   ├── UploadHTTP・UploadNotifier  通信と返事の番号の読み替え・送った割合、macOS の通知
│   ├── Destinations/GyazoDestination  Gyazo（利用者が貼ったアクセストークンで上げる・消す）
│   └── OAuth/                OAuth 2.0 の共通の部品（PKCE・ログインの画面・localhost の受け口・許可証の取り直し・キーチェーン）。いまは使う保存先がないが、ほかの保存先を足すときに使う（テストあり）
├── History/        撮った画像・読み取った文字・録画・アップロード履歴
│   ├── CaptureHistoryEntry   履歴の 1 枚と、残し方（期間・数）・日付ごとのまとめ方・表示の文字の決まり（テストあり）。期間と日付は文字の履歴にも使う
│   ├── CaptureHistory        画像の履歴の保存と読み込み（~/Library/Application Support/Pinshot/History に PNG・縮小画像・一覧の JSON）
│   ├── TextHistoryEntry・TextHistory  読み取った文字の履歴の 1 件と決まり（同じ文字はまとめる・探す。テストあり）と、その保存（同じフォルダに texts.json と、読み取った範囲の画像）
│   ├── ListSelection         一覧の選び方（クリック・⌘・shift・⌘A・矢印）と、キー操作の決まり（ListKeys）。画像・文字・録画・共有の一覧で同じ（テストあり）
│   ├── HistoryListModel      一覧のモデルに共通の選び方と操作の対象の決め方（選んでいるもの・クリック・⌘A・esc・矢印・キー操作の振り分け）。画像・文字・録画・共有の一覧のモデルが従う
│   ├── CaptureHistoryWindowController・HistoryWindowView  履歴のウィンドウ（開くときに編集中の画像の編集を終える・キー操作の振り分け）と、その中身（上の「画像 / 文字 / 録画 / 共有」の切り替え・表示方法・探す欄）
│   ├── CaptureHistoryViewModel・CaptureHistoryView  画像の一覧（複数選択・浮かせる・コピー・保存・消す）
│   ├── TextHistoryViewModel・TextHistoryView  文字の一覧と右の全文の欄（探す・複数選択・コピー・消す・直す・読み取り元の画像を浮かせる）
│   ├── RecordingHistoryViewModel・RecordingHistoryView  録画の一覧（撮った画像と同じ 3 つの表示・複数選択・浮かせて再生・コピー・GIF にしてアップロード（アップロード済みなら前のリンク）・保存・消す）。一覧のファイルは持たず、RecordingStore がフォルダの中身から作る。アップロードした GIF とは、アップロード履歴の sourceName（元の録画のファイル名）で結び付けて印を出す
│   ├── UploadHistoryViewModel・UploadHistoryView  アップロード履歴の一覧（撮った画像と同じ 3 つの表示・複数選択・リンクをコピー・ブラウザで開く・Gyazo からも削除）
│   ├── HistoryComponents     画像・文字・録画・共有の一覧で同じ部品（日付ごとの並べ方（サムネイル・リスト）・日付の見出し・空のときの案内・小さな画像・サムネイルの 1 件と列・行の背景・乗せたときのボタン・「GIF」「PNG」や長さの印・下の帯）
│   └── HistoryNotice         一覧の下に出す短い知らせ（「コピーしました」など。アップロードの途中は消さずに出す）
├── Editor/         書き込みのデータ、描画、書き出し
│   ├── Annotation・AnnotationStyles・Tool・ToolGroup・RGBAColor   書き込みのデータ（Windows 版と形式をそろえる）と、ツールの組
│   ├── AnnotationRenderer・ImageEffects・ImageExporter 描画・モザイクとぼかし・書き出し
│   ├── TextRecognizer        文字の読み取り（Vision）と、読み取った文字を読む順に並べる決まり（テストあり）
│   ├── TextMarkLayout        文字マーカーを、ドラッグした所の文字に合わせて行ごとの四角にする決まりと、その形・画素を見て文字の線がある高さに合わせる処理（TextInk）（テストあり）
│   ├── AnnotationDocument    1 枚の画像の編集データ（書き込み・トリミング・元に戻す履歴）。変えるときは必ずここを通す
│   ├── EditHandle            選んだ書き込みのつまみ（形を直す）
│   ├── EditorState・EditorStyle・StylePreset・EditHistory  編集の状態・スタイルの保存・元に戻す
│   └── Toolbar/              ツールバー（SwiftUI）と、その部品
│       ├── EditorToolbar(+Options)・ToolbarComponents・ToolbarMenuButtons  ツールバー本体（+Options は 2 行目のツールごとのオプション）、共通の部品、メニューを開くボタン
│       ├── TextStylePreview  文字ツールのオプションの見本（書き込みと同じ描き方で、次に入力する文字の見え方を出す）
│       └── FontMenu・TextInputController・ColorPanelController  フォントのメニュー、数字や名前の入力欄、カラーパネル
├── Localizable.xcstrings  画面の言葉の翻訳表（日本語が元で、英語の訳を書く。make l10n-check で抜けを確かめる）
├── InfoPlist.xcstrings    Info.plist の画面に出る文の翻訳表（マイクの許可の説明）
├── Assets.xcassets/ アプリのアイコン（scripts/make-app-icon.swift で描いて書き出す）
├── Licenses/       アプリに同梱するライセンス（Sparkle.txt。make が、取り寄せた Sparkle の配布物から写す）
├── Settings/       設定の値（AppSettings・Shortcut・ExportDecoration）と画面
│   ├── SettingsWindowController  設定のウィンドウ（タブ）
│   ├── General・Pin・Export・History・Share・ShortcutSettingsView   タブごとの画面
│   ├── GyazoSetupView        Gyazo に接続する案内のウィンドウ（アプリの登録 → アクセストークンを作成 → 貼り付けて接続）
│   ├── SettingsComponents    設定の画面の共通の部品（枠・説明の文字・選択肢の Picker。言葉は LocalizedStringResource で受け渡す）
│   └── WelcomeView           使い方と許可の案内
└── Support/        どこからも使う部品
    ├── OverlayPanel          枠のない、前面を奪わないパネルの土台
    ├── PopupMenu・OpenMenus  項目の並びからメニューを作る、開いているメニューを覚えて閉じる
    ├── AppAlert              確かめる・知らせるダイアログ（アプリのアイコン・ウィンドウのシート）
    ├── ScreenGeometry        画面の座標の変換・部品を画面に収める位置・ツールバーと操作バーを画像の下に置く位置・操作パネルを置く位置（テストあり）
    ├── Permissions           画面収録・アクセシビリティ・マイクの許可
    ├── GraphicsHelpers       画像の描き先を作る・画像のファイルを読む（読んだ時点で展開する。あとでファイルが消えても描ける）・縮める
    ├── EditableText          直せる文字の欄（右クリックは、短い編集メニューと、呼ぶ側が足す項目）
    ├── HoverCursor           部品の種類（押せる・動かせる・操作できない）で決めるカーソル
    ├── KeyCode・PercentText  キーの番号の名前、「80%」の表示
    ├── ImageSaver            PNG と録画のファイルを設定に合わせて保存する（浮かせた画像・履歴・録画から使う）
    ├── AppFolders            アプリのデータを置くフォルダ（履歴・浮かせていた画像・録画・アップロード履歴。名前は Info.plist の PinshotDataFolderName で、開発のビルド・更新の試験用アプリは別のフォルダ）
    ├── StoredJSON            そのフォルダに置く一覧の JSON の読み書き（1 件ずつ読み、読めないものだけ飛ばす。そのときは元のファイルを別名で残し、上書きで失わない。テストあり）
    ├── SaveLocation          保存したもの（画像・GIF・動画）を置く場所の決まり（保存先の中を種類ごと（Images・GIF・Videos）・月ごとに分ける。テストあり）
    ├── FeedbackContext       不具合の報告・改善の依頼に自動で付ける情報の並べ方（いつも送る設定 → 使っている様子 → 初期値から変えた設定。中身は画面の言語によらず日本語。テストあり）
    ├── Localization          画面の言葉を、決めた言語で引く（報告用の日本語 LocalizedStringResource.japanese・「開き直す」の案内を選んだ言語で出す localized(in:)）
    ├── HintBubble            ボタンの説明のポップアップ（HoverHints。Pinshot が前面になくても出る。操作バー・編集ツールバー・録画の窓など、どのバーも .hoverHint で出す）
    └── ViewHelpers           前に出ていなくても押せるビュー・マウスの追跡・角の丸い枠（framedBox）・ドラッグで窓を動かす所（WindowDragArea）

PinshotTests/       画面に関係ない処理のテスト（make test）

scripts/            ビルドと配る手順の道具（Makefile から使う）
├── create-signing-cert.sh   開発用の証明書（nexy Dev Signing）をログインキーチェーンに作る（make cert）
├── install-release.sh       製品版を Releases から落として、SHA-256 と証明書を確かめてから入れる（make install-release）
├── vault.sh                 金庫を開けてコマンドを流し、必ず閉める（make dist・make publish）
├── signing-check.sh         配る版用の証明書が使えるか・アプリがその証明書で署名されたかを、指紋（SHA-1）で確かめる（make dist）
├── make-appcast.sh          更新ファイル（zip）に署名して、版の一覧（appcast.xml）を作る。更新の説明は日本語と英語を出し分ける（make publish・make update-test）
├── push-appcast.sh          最新版を取り直してから版の一覧（appcast.xml）を送り、競合時は最大 3 回やり直す（make publish）
├── check-localizations.swift  画面の言葉の訳の抜け・未翻訳・書式指定子・InfoPlist.xcstrings を、ビルドが書き出す一覧と翻訳表を比べて確かめる（make l10n-check）
├── publish-check.sh         公開の前に、Git の状態・タグ・この版の変更（日本語と英語がそろっているか）・更新の鍵を確かめる（make publish）
├── update-test.sh           更新を手元で通しで試す準備をする（make update-test。update-test-key.swift は、その試験用の鍵を作る）
├── update-test-log.sh       更新の試験のあいだの macOS の記録を書き出す（make update-test-log）
├── make-app-icon.swift      アプリのアイコンをコードで描いて、Assets.xcassets に書き出す（make icon）
├── readme-images/           README の絵を作る（make readme-images）
└── release-*.md             リリースの説明（β版の注意・この版の変更・ダウンロードと開き方。make publish がつなげる）

.githooks/          git hooks（push の前に make test を流す。make setup で有効にする）
Vendor/Sparkle/     更新の仕組み（Sparkle）の配布物。make が取り寄せるので、リポジトリには入れない
```

## 設計のメモ

- 書き込みの座標は「元の画像のポイント座標（左上が原点）」で持ち、拡大縮小・トリミングしても変わらない
- 書き込み・トリミング・元に戻す履歴は `AnnotationDocument` が持つ。変更は必ずそのメソッドを通し、「元に戻すに積む」「番号を詰める」などの決まりをそこで守る
- 浮かせた画像やツールバーは、クリックしても前面を奪わないパネル（`OverlayPanel`）で作る。アプリ全体を前に出すと、ほかの浮かせた画像まで前に出てしまうため
- 浮かせた画像どうしの重なりの順番は、押したときだけ変える（`PinPanel`・`PinAccessoryPanel` の `sendEvent`。画像と、その外の部品のどちらを押しても、その画像を前に出す）。マウスを乗せたときやキーになったときは変えない。画像の外の部品（閉じるボタン・操作バーなど）は画像の子ウィンドウなので、`orderFront` で前に出すと親の画像ごと前に出る。そのため `PinAccessory` は、出ていないときだけ `order(.above, relativeTo:)` で画像のすぐ上に置く
- カーソル（`HoverRole`）・キーの番号（`KeyCode`）・画面に収める位置（`ScreenGeometry`）・背景の描き方（`ExportDecoration`）・ダイアログ（`AppAlert`）は、部品ごとに直接書かず、共通の部品を使う
- テスト（`PinshotTests/`）は、アプリを起動せずに動く。画面に関係ないソースを、テストのターゲットに直接入れている（`project.yml`）
- 保存する形（書き込みの種類・項目の名前）を変えると、前の版が残したものを読めなくなる。`StoredFormatTests` に、いまの版が書いた JSON を決まった文字列で持っているので、形を変えるときは前の形を読み替えて引き継ぎ、そのテストの JSON は書き換えない（新しい形のテストを足す）。浮かせていた画像の形を前の版で読めないように変えたら、`SavedPinSession.currentVersion` を増やす

### 署名

- 決まりの全体は、共通のノート「Pinシリーズの決まり」（アプリの ID・証明書・金庫・アドホック署名の扱い）。ここには Pinshot での形だけを書く。Pinshelf と同じ形
- macOS は、画面収録・アクセシビリティ・マイクの許可を、アプリの「同じアプリ」の条件（designated requirement）にひも付けて覚える。アドホック署名は、条件が中身のハッシュなので、ビルドし直すたび・版が変わるたびに別のアプリと見なされ、許可が外れる。決まった自己署名の証明書で署名すると、条件は「アプリの ID ＋ 証明書」になり、版が変わっても同じアプリと見なされる
- ID と証明書は、使い道で分ける

  | 使い道 | ID | 画面の名前 | データのフォルダ | 証明書 |
  |---|---|---|---|---|
  | 配る版（`make dist`・`make publish`） | `app.nexy.Pinshot` | Pinshot | `Pinshot` | `nexy Release Signing`（作者の金庫の中） |
  | 開発のビルド（`make run`・`make install`） | `app.nexy.Pinshot.dev` | Pinshot Dev | `Pinshot Dev` | `nexy Dev Signing`（各自のログインキーチェーン。`make cert`） |
  | 更新の試験（`make update-test`） | `app.nexy.Pinshot.updatetest` | Pinshot UpdateTest | `PinshotUpdateTest` | `nexy Dev Signing` |
  | テスト（`make test`） | `app.nexy.Pinshot.tests` | — | — | `nexy Dev Signing` |

- ビルドの設定は `project.yml` の 3 つ。Debug（`make build`・`make run`）、Install（`make install`。Release と同じ最適化・Hardened Runtime で、ID・名前・データのフォルダ・証明書・空の公開鍵は Debug と同じ。YAML のアンカーで Debug と共有する）、Release（`make dist`）。Pinshot はサンドボックスを使わないので、データのフォルダ（`~/Library/Application Support/<名前>`）を Info.plist の `PinshotDataFolderName` で分ける（`AppFolders`）。分けないと、開発のビルドが配る版の履歴・浮かせた画像を読み、自分の設定（残す期間・数）で消してしまう
- 開発のビルドを置く場所は 1 つ: `make run`（Debug）も `make install`（Install）も、ビルドしたものを `/Applications/Pinshot Dev.app` に写して置き換える（中身は最後に流したほう）。
  ファイルの名前（PRODUCT_NAME）は `Pinshot` のまま変えず、写すときに名前を付ける（フォルダの名前を変えても署名は崩れない）。
  同じ ID のアプリが 2 か所にあると、どちらが開くか・システム設定の許可の一覧（ファイルの名前が出る）でどれが開発版かが分かりにくいので、
  Launch Services には `Pinshot Dev.app` だけを登録し、ビルドのフォルダの `Pinshot.app` は登録を外す（`place_dev_app`）。
  `make build`・`make test`・`make readme-images` は、ビルドのフォルダのまま使う（起動しないため。`make test` は、ビルドのフォルダの `PinshotTests.xctest` を `xctest` で流す）
- 開発のビルド・テスト・アイコンや README の画像を作る道具も、開発用の証明書で署名する。証明書がなければ止まって `make cert` を案内し、`ADHOC=1` を付けたときだけアドホック署名にする（`1` だけを受け付ける。配る版には効かない）。`make build`・`make install` は、ビルドのあとに想定の署名になったかを `codesign -dvv` で確かめる（開発用の証明書は人ごとに違うので、名前で見る）
- 配る版用の証明書と、更新ファイルの署名の鍵（Sparkle・アカウント名 `nexy-release`）は、作者の Mac の鍵付きのキーチェーン（金庫。`~/Library/Keychains/nexy-release.keychain-db`）に入れる（Pin シリーズで共通。作者が Pinshelf の `scripts/create-nexy-keys.sh` で一度だけ作った）。金庫はふだん閉まっていて、検索リストにも入れない（閉まった金庫をほかのプログラムが探すと、パスワードの画面が出るため）。`make dist`・`make publish` は `scripts/vault.sh` を通して、その場でパスワードを聞いて開け、開けている間だけ検索リストに入れ（Xcode は、検索リストにない箱の証明書を `--keychain` を渡しても見つけられない）、終わったら（失敗や control + C でも）閉めて検索リストを戻す。パスワードを打てるターミナルから流したときだけ開け、AI の作業環境のようにターミナルのないところ（標準入力が端末でないとき）からは開けない
- 証明書は名前ではなく指紋（SHA-1）で確かめる。名前は誰でも同じものを作れるため。`make dist` は、署名の前に金庫の証明書の指紋が `project.yml` の Release の `CODE_SIGN_IDENTITY`（Xcode もこの指紋で証明書を選ぶ）と合うか、署名のあとにアプリがその証明書で署名されたかを確かめる（`scripts/signing-check.sh`）。金庫が開いていないと、Release のビルドは「No certificate matching …」で止まり、アドホック署名にはならない
- Apple の Developer ID は使わず、公証も受けていない（初めて開くときに「このまま開く」が要る）
- 配る版と `make install` は Hardened Runtime をオンにする（動いているアプリへの割り込みや、部品の差し込みを断る。Pin シリーズで共通。公証にも要る）。Debug ではアプリのコードを `Pinshot.debug.dylib` に分けて読み込むので、自前の証明書でも読み込めるよう、Debug だけ切っている。オンにしたので、権限（entitlements）を 2 つ足している
  - **ライブラリの検証を切る**（`cs.disable-library-validation`）：Team ID のない署名（自己署名の証明書・アドホック署名）では、Hardened Runtime のままだと、埋め込んだ Sparkle の読み込みを断られる（Pinshelf・Pinstage と同じ）
  - **マイク**（`device.audio-input`）：Hardened Runtime では、この権限がないとマイクの音が録れない。画面収録とアクセシビリティは、権限なしで使える
- 埋め込んだ Sparkle は、Xcode が本体だけを証明書で署名し直し、中の部品（`Autoupdate`・`Updater.app`・XPC サービス）は配布物の署名のまま
- 配る版（Release）と `make install`（Install）には、デバッガをつなぐための許可（`get-task-allow`）を入れない（`CODE_SIGN_INJECT_BASE_ENTITLEMENTS = NO`。何もしないと、Xcode がビルドのときに足す）
- 2026-11 に、ID（前は `dev.portfolio.pinshot`）と署名（前は `yzanbo Code Signing`。その前の 0.4.1 まではアドホック署名）を改め、0.1.0 から出し直した（前の版からは更新しない）

### 更新

Developer ID に登録しない前提で、[Sparkle](https://sparkle-project.org) 2 を使う（Pinshelf と同じ形。検討の経緯は、Pinshelf のノート「更新の仕組みの方針」にまとめてある）。

- **取り込み方**: 公式の配布物（`Sparkle.framework` と道具）を `make` が取り寄せ、決めてある SHA-256 と合うことを確かめて `Vendor/Sparkle` に置く。Swift パッケージにしないのは、取り寄せる版と中身を固定し、道具（`generate_appcast` など）も同じ配布物から使うため。Sparkle の版を上げるときは、`Makefile` の `SPARKLE_VERSION` と `SPARKLE_SHA256` を一緒に変える
- **本物かの確かめ**: 更新ファイル（zip）は、作者の EdDSA の鍵で署名する。アプリには公開鍵（`SUPublicEDKey`。`project.yml` の `PINSHOT_UPDATE_PUBLIC_KEY`）を入れ、Sparkle が署名を確かめてから入れ替える。鍵は Pin シリーズで共通で、秘密鍵は作者の金庫の中にあり、`generate_appcast` が版の一覧を作るときに zip に署名する（`sign_update` は使わない）。公開鍵の入っていないビルド（開発のビルド。`project.yml` の Debug と Install は空にする）では、更新の機能を出さない（`SparkleUpdater.start` が nil を返す。配る版を「新しい版」と見て入れ替えないように）
- **「このまま開く」が要らない理由**: Sparkle が自分でダウンロードして確かめた版からは、ダウンロードのしるし（quarantine）を外す。だから、更新で入れた版は Gatekeeper に止められない
- **許可が外れない理由**: どの版も同じ証明書で署名しているので（上の「署名」）、入れ替えた版も同じアプリと見なされる。リリースの前に `make update-test` で確かめる（docs/TESTING.md）
- **サンドボックス**: Pinshot は使っていないので、入れ替えは Sparkle の中の部品（Autoupdate）がそのまま行う。Pinshelf のような、入れ替え役の XPC サービス（`SUEnableInstallerLauncherService`）・通信の許可（`network.client`・`mach-lookup`）は要らない（Pinstage と同じ）
- **知らせ方**: メニューバーに常駐するアプリなので、自動で見つけた新しい版は画面に割り込ませず、アイコンの印とメニューで知らせる（Sparkle の「控えめな知らせ」の作法。`standardUserDriverShouldHandleShowingScheduledUpdate` で、いつも自分で受け持つ）。メニューから選ぶと、Sparkle の更新の画面が前面に出る。知らせの決まりは Pin シリーズ共通（共通のノート「Pinシリーズの決まり」の 7 の節）
- **確かめる間隔**: 1 時間に 1 回（`SUScheduledCheckInterval` 3600。Sparkle が受け付けるいちばん短い間隔）。起動したときは、前に確かめてから 1 時間以上たっていれば、すぐ確かめる。版の一覧は小さな XML 1 つなので、1 時間ごとでも GitHub への負担は小さい
- **印の形**: カメラのアイコンの右下を丸く切り抜き、下向きの矢印を抜いた丸を置いたものに替える（`MenuBarIcon`）。テンプレート画像のままにして、色は付けない（メニューバーの色付きの点は、マイク・カメラの使用中の印と紛れやすい）。Pinshelf は丸を直径 10pt にしているが、Pinshot でそうするとカメラのレンズが欠けるので、直径 8.4pt にした（PNG に書き出して見比べた）。録画中・アップロード中は、それぞれのアイコンを出し、終わってから印入りに戻す
- **印を消すとき**: 印は「まだ入れていない新しいバージョンがある」の意味で、インストールするかスキップするまで出しておく。Sparkle の説明書は「画面を見てもらったら印を消す」作り（`standardUserDriverDidReceiveUserAttention`）を勧めるが、それだと更新の画面を開いて「あとで通知」で閉じただけで消え、次に自動で確かめるまで戻らないので使わない。見つけた版とビルド番号を `UserDefaults` に保存し（`AppUpdates`）、起動したときに今の版より新しければ印を戻す（終了しても消えないように）。消すのは、利用者が「このバージョンはスキップ」を選んだとき（`updater(_:userDidMake:forUpdate:state:)` の `.skip`）・確かめ直して新しい版がなかったとき（`updaterDidNotFindUpdate`。通信の失敗では呼ばれない）・入れて今の版が同じか新しくなったとき。Sparkle の受け口は任意のメソッドで、Swift での名前を間違えてもエラーにならず呼ばれないだけなので、`#selector(SPUUpdaterDelegate.updater(_:userDidMake:forUpdate:state:))` のような型検査で確かめた
- **Dock**: 更新の画面は Sparkle のウィンドウで、開け閉めを自分では知れないので、確かめ始めてから確かめ終えるまで、名前付きの印で Dock に出しておく（`DockIcon.hold`・`release`）
- **確認中の小窓の長さ**: 問い合わせはすぐ終わり、「アップデートを確認中…」の小窓が一瞬で閉じてちらついて見えるので、Sparkle の標準の画面（`SPUStandardUserDriver`）を `PacedUserDriver` で包み、小窓を少なくとも 0.5 秒は出してから結果の画面に渡す（そのため `SPUStandardUpdaterController` ではなく、`SPUUpdater` を自分で作る）
- **画面の側との分け方**: Sparkle を読み込むのは `SparkleUpdater` だけ（不具合の報告のフォームの部品 FeedbackKit も同じく `FeedbackReporter` だけが読み込み、メニューには AppDelegate が処理を渡す）。メニューと設定は `AppUpdates`（状態）を通して使う。Sparkle なしでアプリのコードをビルドする `make readme-images` と、テストのため
- **版の一覧**: `appcast.xml` は、組織 nexy-apps の GitHub Pages のリポジトリ（[nexy-apps.github.io](https://github.com/nexy-apps/nexy-apps.github.io)）の `pinshot/appcast.xml` に置き、アプリは `https://nexy-apps.github.io/pinshot/appcast.xml` から読む（`SUFeedURL`。配ったあとは変えない。のちに独自のドメインを付けても、GitHub Pages が同じ道筋のまま転送し、Sparkle は転送をたどる）。アプリのリポジトリには置かない。β版は GitHub の「最新の版」に出ないので、Releases の latest は使えない。載せるのは、いちばん新しい版だけ。この版の変更（`scripts/release-changes.md`）を、Markdown のまま埋め込む（「**English:**」の行から後ろは英語の説明にする。下の「画面の言葉」）
- **版の比べ方**: Sparkle は `CFBundleVersion`（ビルド番号）で新旧を比べる。出すたびに必ず上げる
- **記録**: 起動のたびに、版・画面収録とアクセシビリティの許可・「ログイン時に起動」を、macOS の記録に 1 行残す（`AppDelegate.logLaunch`。subsystem は `app.nexy.Pinshot`）。入れ替えのあとに許可が引き継がれたかを、あとから確かめられる
- **試験用アプリ**: `make update-test` は、別の ID（`app.nexy.Pinshot.updatetest`）・別の名前・別のデータのフォルダ（Info.plist の `PinshotDataFolderName`。`AppFolders`）で作り、開発用の証明書で署名する。Gyazo のアクセストークンのキーチェーンの名前は、アプリの ID から作るので（`KeychainTokenStore`。配る Pinshot では `app.nexy.Pinshot.upload`）、開発のビルド・試験用アプリでは自然に分かれる
- **ライセンス**: Sparkle のライセンス（MIT など）は、配るものに全文を含める決まり。`Pinshot/Licenses/Sparkle.txt` として同梱する（`make` が、取り寄せた配布物から写す）

### 版とリリース

- 版（`CFBundleShortVersionString`）とビルド番号（`CFBundleVersion`）は `project.yml` で決める。出すたびに両方を上げ、`scripts/release-changes.md`（この版の変更）を書き直す（書き方は Pin シリーズで共通。ファイルの頭の覚え書きと、共通のノート「Pinシリーズの決まり」の 7 の節の「リリースの説明の書き方」）
- `make publish BETA=1` で β版としてプレリリースにする（タグは `v<版>-beta.1`。説明の先頭に `scripts/release-notes-beta.md` の注意が付く）。正式版は `BETA` を付けずに `make publish`
- `make publish` は、先にコミット済みで GitHub の main と同じか・タグがまだないかを確かめ（`scripts/publish-check.sh git`）、この版の変更に、版の合う見出し・日本語の変更点・英語の説明がそろっているかを確かめて（`publish-check.sh notes`）、版の一覧の置き場所を `build/appcast-site` に取り寄せてから、金庫を開け、金庫の更新の鍵が `project.yml` の公開鍵と合うかを確かめる（`publish-check.sh key`）。そろっていなければ何も作らずに止まる。そのあと、DMG と zip を作り、`build/appcast-site` の `pinshot/appcast.xml` を作り直し、Release を作ってから、版の一覧をコミットしてプッシュする（アプリのリポジトリの main には何も送らない）。置き場所は Pin シリーズの 3 つで共有するので、プッシュは `scripts/push-appcast.sh` が、送る直前に置き場所の最新を取り直し（main のブランチごと合わせる）、その上に `pinshot/appcast.xml` だけを置き直してから行い、断られたら 3 回までやり直す（取り寄せてからビルドと署名の数分の間に、ほかのアプリが先に送ると、そのままでは断られて「Release は出たのに版の一覧が古い」になるため。2026-11 に 2 回起きた）。止まったときは、出てくるコマンドをもう一度流せば送り直せる。版の一覧に署名するとき、Mac が画面で金庫のパスワードをもう一度聞く（金庫は開いているが、更新の鍵を確認なしに使ってよい道具に `generate_appcast` が入っていないため。「許可」で進める）。Release は `gh` に `--repo nexy-apps/pinshot` を渡して作る（手元には写しの `yzanbo` など、送り先がほかにもあるため）
- 更新ファイルの署名の鍵（EdDSA）は Pin シリーズで共通の 1 本で、作者の金庫の中にある。失くすと更新を届けられなくなるので、控えを Mac の外に保管してある（決まりは共通のノート「Pinシリーズの決まり」）
- テストは手元だけで流す（GitHub Actions では流さない）。`make setup` で git hooks（`.githooks/pre-push`）を有効にすると、push の前に `make test` が流れ、失敗したら push を止める
- リリースの前に、`make update-test` で、更新しても許可が引き継がれることを確かめる（docs/TESTING.md）

### 画面の言葉（日本語と英語）

決まりは Pin シリーズで共通（共通のノート「Pinシリーズの決まり」の 16 の節）。

- 日本語が元の言語で、英語の訳を String Catalog（`Pinshot/Localizable.xcstrings`）に書く。キーは日本語の文そのもの。Info.plist の画面に出る文（マイクの許可の説明 `NSMicrophoneUsageDescription`）は `Pinshot/InfoPlist.xcstrings` で訳す
- 画面の言語は、起動したときに Pinshot が決める（`InterfaceLanguage`。`main` の最初）。初めは「自動」で、Mac のいちばん上の言語が日本語なら日本語、ほかは英語。macOS に任せると、「ドイツ語、日本語」のように対応していない言語の次に日本語を置いた人も日本語になるので、決めた言語を、起動したときだけ効く設定（引数のドメイン。`UserDefaults.setVolatileDomain`。保存はしない）に入れる。起動の引数で `-AppleLanguages` を渡したとき（英語の画面を確かめるときなど）は、それを使う
- 設定の「一般」→「言語」で、自動・日本語・English を選べる（`AppLanguage`）。選んだ言語は、アプリの設定の `AppleLanguages` に書く（自動なら消す）。macOS のシステム設定でアプリごとに選んだ言語と同じ置き場所なので、どちらで変えても食い違わない。macOS は起動したときに言語を決めるので、選んだ言語がいまの言語と違えば「開き直す」ボタンを出す（案内とボタンは、選んだ言語で出す。いまの画面の言語が読めない人が、自分の言語を選んだときにも読めるように。`locale` を決めて引く `localized(in:)`。`Localization`）。開き直すときは、新しい Pinshot を開いてからいまの Pinshot を終了し（終了するときに浮かせている画像を保存する）、新しい Pinshot は前の Pinshot が終わるのを待ってから動き始める（`AppRelaunch`。保存し終える前の画像を読まない・ショートカットやメニューバーのアイコンが 2 つ同時に動かないように。待っている間に終わるときは保存しない）。画面収録を許可したあとの「Pinshot を開き直す」も同じ仕組みで開き直す
- SwiftUI に文字をそのまま書いたところは自動で訳の対象になる。自前の部品（`SettingTitle`・`SettingsNote`・`OptionPicker`・履歴の部品・ツールバーの部品など）と選択肢の名前（`label`）は `LocalizedStringResource` で受け渡す。AppKit（メニュー・ポップアップの説明・ウィンドウの題名・ダイアログ・通知）と、`String` を返すところは `String(localized:)` で書く。訳の対象として書き出されるのは、リテラルを直接書いたときだけ。訳さずにそのまま出す文字（訳したあとの `String`・記号）を受ける部品は、`hoverHint(verbatim:)`・`SegmentButton(verbatim:)` のように別の名前にする（同じ名前で `String` と `LocalizedStringResource` を重ねると、引数によっては `String` の方が選ばれ、リテラルが訳されないまま気づけないため）
- 「3 枚」などの件数は、翻訳表の複数形の書き分けで英語の 1 image / 2 images を分ける（数が 2 つある「%lld 文字・%lld 行」は、置き換え（substitutions）で分ける）。語順が変わる文は、つなぎ合わせずに文ごと訳す
- テストで流すファイル（`project.yml` の PinshotTests の sources）にも画面の言葉があるが、テストのバンドルには翻訳表を入れないので、テストでは画面の言葉がいつも日本語（翻訳表のキー）で返る。日本語の文を確かめるテストは、これを前提にしている（`InterfaceTextTests`）
- アプリが付けて保存する名前は、画面の言語によらず決まった名前にする（2026-11-30 に作者と決めた）。保存先を種類ごとに分けるときのフォルダは `Images`・`GIF`・`Videos`、録画のファイル名は「Pinshot Recording 日付 時刻」（前の版の「画像」「動画」のフォルダ・「Pinshot 録画 …」のファイルは、そのまま残る）。画像のファイル名「Pinshot 日付 時刻」と、上げるときのファイル名は前から言語によらない
- 不具合・改善の依頼の報告に付ける設定の一覧は、画面の言語によらず日本語のまま送る（作者が読むため）。選択肢の名前や件数は、`LocalizedStringResource.japanese`（`Localization`。日本語を指定して引く。翻訳表の元の言語なので、引数を埋めたキーの日本語が返る）を使う。言語を変えたときは「一般：言語」を送る。記録（Logger）も日本語のまま。Gyazo に渡す値・受け取る文も訳さない
- フォームの部品（FeedbackKit 0.1.5）は、アプリがいま使っている言語で出る。部品に翻訳表のバンドルが入ったので、署名の証明書をコマンドラインで渡すときは `CODE_SIGN_STYLE=Manual` も渡す（Makefile の `DEV_SIGN_FLAGS`・update-test.sh。Pinshelf と同じ）。渡さないと、部品のバンドルが自動の署名のまま「requires a development team」で止まる
- Xcode の画面でビルドすると、翻訳表に新しい言葉が自動で足されるが、`make build`（xcodebuild）では足されない。言葉を足したり変えたりしたら `make l10n-check` を流し、出てきた言葉を英語の訳と一緒に翻訳表に書き足す
- 更新の画面の説明は、`scripts/release-changes.md` の「**English:**」の行から後ろを英語の説明として、版の一覧に `xml:lang="ja"`・`xml:lang="en"` の 2 つの説明を載せる（`make-appcast.sh`）。Sparkle が使う人の言語に合うほうを選ぶ
