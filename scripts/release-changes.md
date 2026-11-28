## この版の主な変更（0.2.2-beta.1 から）

<!-- 出すたびに、この版の変更に書き直す（make publish が、リリースの説明の先頭に入れる） -->

0.1.x・0.2.x を入れている場合は、アプリの中から更新できます（メニューバーのアイコン →「アップデートを確認…」。自動でも確かめます）。画面収録などの許可は、取り直さずにそのまま使えます。

### 直したこと

- 「不具合の報告・改善の依頼…」のフォームで、日本語などを変換している途中にほかの欄へ移ったり、欄の外を押したり、ほかのウインドウに移ったりすると、変換中の文字が消えることがあったのを直しました。いまは、変換中の文字を確定させてから移ります。変換中に「送る」を押したときや、フォームを閉じたときも、確定させてから送る・書きかけに残すようにしました

**English:** Fixed an issue in the bug report / feature request form (「不具合の報告・改善の依頼…」) where text still being composed with a Japanese (or other) input method could be lost when moving to another field, clicking outside the field, switching windows, or closing the form. Composing text is now committed first, including when you press Send. If you have 0.1.x or 0.2.x, you can update from the menu bar ("アップデートを確認…"); permissions such as Screen Recording are kept.
