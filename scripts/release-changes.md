## この版の変更（0.3.1）

<!-- 出すたびに、この版の変更に書き直す（make publish が、リリースの説明の先頭と、アプリの中の更新の画面に入れる） -->
<!-- 書き方は Pin シリーズで共通（共通のノート「Pinシリーズの決まり」の 7 の節）：小見出しは「新しいこと → 変えたこと → 直したこと」のうちあるものだけ。各行は「**一言。** くわしい説明」。最後に **English:** で変更だけを短く（この行から後ろは、英語の人のアプリの更新の画面にも出る）。更新のしかた・「設定は残る」は書かない（release-notes.md にある） -->

### 新しいこと

- **英語の画面で使えるようにしました。** Mac のいちばん上の言語が日本語なら日本語、それ以外なら英語で出ます。メニュー・設定・範囲を選ぶ画面・浮かせた画像の操作バーと編集のツールバー・履歴のほか、不具合の報告・改善の依頼のフォームも英語になります
- **設定で画面の言語を選べるようにしました。** 設定の「一般」→「言語」で、「自動」「日本語」「English」から選べます。変えたら「開き直す」を押すと、その言語で開き直します（浮かせていた画像は、そのまま戻ります）

### 変えたこと

- **保存先を種類ごとに分けるときのフォルダの名前を、「Images」「GIF」「Videos」にしました。** 画面の言語によらず、この名前です。前の版で作られた「画像」「動画」のフォルダは、そのまま残りますが、これからは使いません
- **録画のファイル名を「Pinshot Recording 日付 時刻」にしました。** 画面の言語によらず、この名前です。前の版で録ったファイルの名前は変わりません
- **画面収録を許可したあとの「Pinshot を再起動」で、前の Pinshot が終わるのを待ってから開き直すようにしました。** 浮かせていた画像を保存し終えてから、新しい Pinshot が動き始めます

**English:** Pinshot is now available in English. It uses Japanese if your Mac's primary language is Japanese, and English otherwise — including the bug report / feature request form. You can also choose the language in Settings > General > Language; click "Reopen" to switch (your pinned images are kept). When saving into separate folders by type, the folders are now named "Images", "GIF", and "Videos" in every language (existing "画像" / "動画" folders are left as they are), and recordings are now named "Pinshot Recording <date> <time>".
