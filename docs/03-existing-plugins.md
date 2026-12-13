# 03. 既存プラグイン候補

> **方針: 既存プラグインも必要最小限**（[ADR-0006](adr/0006-minimal-customization-logic-outside-redmine.md)）。プラグインはバージョンアップ時の確認・修正コストの主因になるため、「標準＋AI で代替できない」かつ「メンテ状況が良い」ものに限る。フェーズ 1〜2 は **プラグインなし** で進め、不便が具体化したものだけ追加する。

> 以下は **候補リスト** であり、採用前に必ず「Redmine 6.x 対応」「最終更新日」「ライセンス」を検証する。
> Redmine 6 では Rails 7.2・Zeitwerk 前提の変更があり、古いプラグインは動かないことが多い。

## 1. 評価観点

| 観点 | 基準 |
|---|---|
| 対応バージョン | 採用する Redmine バージョンで動作確認できること（CI で起動 + 主要画面の E2E） |
| メンテ状況 | 直近 1〜2 年以内に更新、Issue への反応がある |
| ライセンス | GPL 互換 OSS。商用版（Pro）は費用対効果で個別判断 |
| 侵襲度 | コアのモンキーパッチが少ない、DB マイグレーションのロールバックが可能 |
| 代替可能性 | 標準機能＋AI（`pm-mcp`）で代替できない |

## 2. 候補

| 分類 | プラグイン | 用途 | 備考 / 判断 |
|---|---|---|---|
| 画面カスタマイズ | **View Customize**（redmine_view_customize） | 画面ごとに JS/CSS を差し込み | 国内で定番。小さな UI 改善はカスタムプラグインを作らずこれで対応 → **採用有力** |
| チケットテンプレート | **Issue Templates**（redmine_issue_templates） | トラッカー別の記述テンプレート | 不具合報告・変更要求の書式統一 → **採用有力** |
| カンバン / アジャイル | RedmineUP Agile（Light 版は無償） | カンバンボード | 無償版の機能範囲と 6.x 対応を確認 → 検討 |
| チェックリスト | RedmineUP Checklists（Light 版は無償） | チケット内 ToDo | 同上 → 検討 |
| ダッシュボード・マクロ | Additionals（AlphaNodes） | ダッシュボード、Wiki マクロ多数 | F08 と一部重複。ダッシュボード枠組みとして使えるか評価 → 検討 |
| Wiki 拡張 | Wiki Extensions | Wiki のタグ・コメント・メニュー | 議事録・手順書用 → 検討 |
| 文書管理 | DMSF | 成果物の版管理・承認 | 重量級。添付＋Wiki で足りるなら不採用 → 保留 |
| Excel 出力 | XLSX format issue exporter 系 | 一覧の xlsx 出力 | F10 で自作するなら不要 → 保留 |
| チケット詳細の即時編集 | Issue Dynamic Edit | チケット画面でフィールドを直接編集 | F01 と方向性が近いが詳細画面向けで補完関係 → 検討 |
| 通知 | Redmine Messenger | Slack / Teams / Mattermost 通知 | → 検討 |
| 添付プレビュー | Lightbox 系 | 画像・PDF プレビュー | → 検討 |
| 商用（参考） | Lychee（ガント・EVM 等）, RedmineUP Pro 版 | 高機能ガント・リソース管理 | 有償。カスタム開発コストと比較して判断 |

## 3. 導入方式

- `docker/redmine/plugins.lock.yml` にプラグイン名・リポジトリ URL・**コミットハッシュ/タグ固定** で列挙
- Dockerfile のビルド時に取得・`bundle install`、起動時に `redmine:plugins:migrate`
- バージョン更新は PR 単位で行い、CI で起動テスト・E2E を通してからマージ

```yaml
# 例: docker/redmine/plugins.lock.yml
plugins:
  - name: view_customize
    repo: https://github.com/onozaty/redmine-view-customize
    ref: vX.Y.Z        # 検証済みタグを固定
  - name: redmine_issue_templates
    repo: https://github.com/agileware-jp/redmine_issue_templates
    ref: <commit-sha>
```
