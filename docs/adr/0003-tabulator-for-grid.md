# ADR-0003: グリッド部品に Tabulator を採用

- ステータス: 保留（[ADR-0006](0006-minimal-customization-logic-outside-redmine.md) により UI プラグインはパイロット後に判断。作る場合の選定として残す）
- 日付: 2026-12-13

## 背景
Excel ライク編集（F01）とチケットツリー（F02）には、セル編集・Excel からの貼り付け・範囲選択・Undo・ツリー表示・仮想スクロールを備えたグリッドが必要。

## 検討した選択肢
| 候補 | ライセンス | ツリー | 備考 |
|---|---|---|---|
| Tabulator | MIT | ○ | 必要機能を OSS で網羅 |
| AG Grid Community | MIT | ×（Enterprise のみ） | 範囲選択・クリップボード高度機能も Enterprise |
| Handsontable | 非商用のみ無償 | ○ | 業務利用は有償ライセンス |
| Jspreadsheet CE | MIT | △ | スプレッドシート寄りで Redmine の型付き列との相性を要検証 |

## 決定
Tabulator を採用し、`pm_core` に Redmine 列型（日付・リスト・ユーザー・カスタムフィールド）用のエディタ／フォーマッタを実装して共通化する。

## 結果
- ライセンス費用なしで F01・F02 を同じ部品で実装できる
- 大量行・複雑な結合セルなど Excel 完全互換は目指さない
