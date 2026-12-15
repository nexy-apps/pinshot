# Pinshot 開発の決まり

## 方針・クロスプラットフォーム
- キャプチャを最前面に浮かせて編集できるアプリ。Mac は Swift（AppKit + SwiftUI）で先に作り、Windows は後から C#（WinUI 3 / WPF）の別アプリとして作る（Tauri 等で共通化しない）。
- Mac へ機能を追加するときはノートフォルダの `仕様.md`（共通仕様）も更新する。描画データ形式（画像ポイント座標・RGBA・Codable）は Windows と JSON でそろえる前提を保つ。

## 禁止事項（他アプリ・作業環境アプリ名）
- コード・コメント・文書・コミットメッセージ・PR の本文・リリースノートに、ほかのアプリ・競合アプリ・AI の作業環境アプリの名前や環境変数名を書かない。
- 例外: macOS とその標準機能（⌘⇧4 等）、Gyazo（機能として組み込む上げ先）、同じ作者の Pin シリーズ（Pinshot・Pinshelf・Pinstage）、コミットの `Co-Authored-By`。
- AI の作業環境は「AI の作業環境（砂場）」と書き、手本にしたことは名前を出さず理由・形・手順そのものを書く。

## AI の作業環境（砂場）でのビルド・テスト・リリース
- ビルド確認は `/usr/bin/make build DERIVED_DATA=build-check ADHOC=1` を使う（本物の `build/` を仮署名で上書きすると画面収録の許可が外れるため別フォルダに分ける）。
- `Install` 構成（`make install`）はプロジェクト内 `build/` だと `actool` が拒否されるため、検証は `-derivedDataPath "$TMPDIR/pinshot-install"` で行い、本番の `make install` は利用者のターミナルで実行する。
- `make test`（開発用証明書 `nexy Dev Signing`）は砂場でもそのまま通る。必要に応じて `/usr/bin/make test DERIVED_DATA=build-check ADHOC=1`（`xcrun xctest` 直実行、`xcodebuild test` は不可）を使う。
- 砂場での実装・ビルド注意:
  - SwiftUI マクロ（`@State` 等）が展開できない場合は `ObservableObject`＋`@ObservedObject` を使う。
  - `_SwiftifyImport` マクロ付き C API（`malloc` 等）の警告を避けるため配列＋`withUnsafeMutableBytes` を使う。
  - Core Image のぼかしは砂場で失敗するため `vImage` を使う。
  - 単独 Swift スクリプトを `swiftc` でビルドするときは `-module-cache-path` を作業フォルダか `$TMPDIR` に向ける。
  - 起動（`open`・`make run`）は砂場で止められるため利用者に依頼する。
- DMG 作成（`diskutil image create`）および配る版の署名（金庫が必要）は砂場では行えない。事前確認は `make build`・`make test` 等で行い、本番の `make dist`・`make publish BETA=1` は利用者のターミナルで実行してもらう。
- **`.app` や `.framework` の中に `cd` しない**: バンドル内へ移動すると作業環境が内部に隠しファイルを作って `codesign --verify --strict`（`scripts/signing-check.sh`）を壊すため、絶対パスで読む。できてしまったら削除し、`build/Build/Products` 内の写しも消す。

## Git・PR・配布
- 本家は `nexy-apps/pinshot`（詳細は共通ノート「Pinシリーズの決まり.html」）。PR 作成・マージ・Release では常に `--repo nexy-apps/pinshot` を渡す。
- 配る版用証明書（`nexy Release Signing`）と Sparkle 更新鍵は鍵付きキーチェーン（金庫。詳細は共通ノート「Pinシリーズの決まり.html」参照）で管理する。**AI は金庫に触れない（読むだけの `security` コマンドも実行しない）**。
- コミット作者は `yzanbo <272202016+yzanbo@users.noreply.github.com>`（異なる場合は push 前に利用者へ知らせる）。
- PR マージ時は必ず `--delete-branch` を付ける。取り込み方（`--rebase`・`--squash`・`--merge`）は PR ごとに判断し、迷うときは理由を添えて聞く。
- 砂場の Bash は `.git/config` へ書けない。認証が必要な push は `git -c credential.helper= -c 'credential.helper=!gh auth git-credential' push` を使う。
