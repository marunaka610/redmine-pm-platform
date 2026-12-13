# 04. カスタマイズ方針と拡張設計

> 方針: **Redmine 本体はほぼ素のまま使い、独自ロジックは Redmine の外（MCP サーバー `pm-mcp`）に置く**（[ADR-0006](adr/0006-minimal-customization-logic-outside-redmine.md)）。
> UI プラグインはパイロットで要望が出たら作る。設計案は本書の付録に残す。

## 1. カスタマイズの階層

| 階層 | 中身 | 作るもの | 時期 |
|---|---|---|---|
| L0: 標準設定 | トラッカー・ステータス・ワークフロー・カスタムフィールド・Wiki テンプレート・ロール | シード用スクリプト（設定のコード化, [05](05-redmine-config.md)） | フェーズ 1 |
| L1: Redmine 外のロジック | 集計・計算・点検・書込ガードレール・帳票下書き | **`pm-mcp`**（TypeScript, [07](07-ai-integration.md)）＋ Claude Code スキル | フェーズ 1〜4 |
| L2: 既存プラグイン | 代替が難しく、メンテ状況が良いもののみ（View Customize、Issue Templates 等） | 選定と固定バージョン同梱（[03](03-existing-plugins.md)） | フェーズ 2〜 |
| L3: UI プラグイン | グリッド編集・WBS ツリー・帳票画面・品質/EVM 画面 | 付録の設計案から必要なものだけ | **パイロット後** |

## 2. 機能ごとの実現方法（最小構成）

| 機能 | 最小構成での実現 | AI の役割 | L3 で作る場合 |
|---|---|---|---|
| Excel ライク入力 | 標準 CSV インポート、標準の一括編集 | Excel の表を渡す →（確認）→ 一括登録 | `pm_grid` |
| WBS / チケットツリー | 標準の親子チケット＋カスタムフィールド「WBS 番号」 | WBS 案の生成・採番・並べ替え・ツリー表示（Markdown / 表で出力） | `pm_wbs` |
| 計画書・完了報告書・週報 | Wiki ページ（テンプレートから生成）、承認は「文書承認」トラッカー | 実績を集計して下書きを書く。承認は人 | `pm_documents` |
| 不具合曲線・テスト消化 | データは標準（不具合トラッカー・テスト実績トラッカー・計画値のカスタムフィールド） | `pm-mcp` が曲線データ・収束予測を算出し、AI がグラフ画像を生成して Wiki / チケットに添付 | `pm_quality` |
| EVM・バーンダウン・要員負荷 | データは標準（予定工数・進捗率・作業時間・ジャーナル） | `pm-mcp` がジャーナルから過去値を再構成して算出 | `pm_dashboard` |
| データ品質点検 | - | `pm-mcp` の点検ルールで一覧化 | - |

## 3. `pm-mcp` に置くロジック

| モジュール | 内容 |
|---|---|
| `sync` | REST API から更新日時で差分取得し、ローカルキャッシュ（SQLite, データ EBS 上）を維持。ジャーナルも保持 |
| `wbs` | WBS 番号の採番・再採番、ツリー構築、親への集計（予定工数・実績・進捗） |
| `quality` | 不具合の累積検出/解決曲線、ゴンペルツ / ロジスティック曲線のフィッティング、収束予測、品質メトリクス |
| `evm` | 指定日時点の予定工数・進捗率をジャーナルから復元し PV/EV/AC・SPI/CPI を算出 |
| `lint` | データ品質ルール（期日なし・担当なし・親子の期間矛盾・長期放置・WBS 番号欠番 等） |
| `docs` | Wiki テンプレートの展開、実績値の差し込み、週報・完了報告書の下書き |
| `guard` | 書込の dry-run・件数上限・削除禁止・操作ログ |

計算ロジックを Redmine の外に置くことで、Redmine のバージョンに依存せず、将来ほかのツール（Jira 等）へ移る場合も移植しやすい。

---

## 付録: UI プラグイン設計案（パイロット後に判断）

> 以下は「標準 UI＋AI では不便」という要望がパイロットで出た場合に作る UI プラグインの設計案。作る場合も、計算ロジックは `pm-mcp` と共有できるよう API ファーストで作る。

### A-1. 構成

機能単位で Redmine プラグインを分割し、共通部品を `pm_core` に置く。各プラグインは `pm_core` に依存する。

> **API ファースト**: 各プラグインは画面より先に JSON API（`.json`, API キー認証対応）を定義し、画面もその API を使う。
> AI からはこの API を自作 MCP サーバー `pm-mcp`（`mcp/` ディレクトリ, [07](07-ai-integration.md)）経由で利用する。

| プラグイン | 機能 | 主な画面 | 独自テーブル |
|---|---|---|---|
| `pm_core` | 共通 JS/CSS バンドル、グリッド部品、集計サービス、権限定義、設定画面 | - | なし |
| `pm_grid` | F01 Excel ライク編集、F10 xlsx 入出力 | プロジェクトメニュー「グリッド」 | なし |
| `pm_wbs` | F02 チケットツリー / WBS | プロジェクトメニュー「WBS」 | `pm_wbs_positions` |
| `pm_documents` | F03 計画書, F04 完了報告書, F09 週報, F17 ゲート承認 | プロジェクトメニュー「PM 文書」 | `pm_documents`, `pm_document_versions` |
| `pm_quality` | F05 不具合曲線, F06 テスト消化, F07 品質メトリクス, F16 レビュー集計 | プロジェクトメニュー「品質」 | `pm_test_progresses`, `pm_size_metrics` |
| `pm_dashboard` | F08 EVM・バーンダウン, F15 要員負荷, ポートフォリオ | プロジェクトメニュー「ダッシュボード」, トップメニュー | `pm_snapshots`（日次集計キャッシュ） |

```
plugins/
├── pm_core/
│   ├── init.rb
│   ├── app/ (controllers, models, views, helpers)
│   ├── assets/              # ビルド済み JS/CSS（frontend/ から生成）
│   ├── config/ (routes.rb, locales/ja.yml, en.yml)
│   ├── db/migrate/
│   ├── lib/
│   └── test/
├── pm_grid/ ...
└── frontend/                # 全プラグイン共通のフロントエンドソース（TypeScript + Vite）
```

### A-2. 技術選定

| 領域 | 選定 | 理由 |
|---|---|---|
| サーバ | Redmine プラグイン（Rails）。コアへのパッチは `prepend` で最小限 | Redmine 標準の権限・ワークフロー・クエリを再利用できる |
| フロントエンド | TypeScript + Vite でビルドし、プラグインの `assets/` に配置 | Redmine 本体の jQuery/Sprockets に依存せず独立して開発できる |
| グリッド | **Tabulator**（MIT） | セル編集・クリップボード（Excel 貼り付け）・範囲選択・Undo・**ツリーデータ**・仮想スクロールを OSS で網羅。AG Grid はツリーが有償版、Handsontable は商用ライセンスが必要 |
| グラフ | **Apache ECharts**（Apache-2.0） | 累積曲線・複合グラフ・画像出力が容易。軽量にしたい場合は Chart.js |
| 曲線フィッティング | サーバ側 Ruby で実装（非線形最小二乗: ガウス・ニュートン / LM 法） | 外部依存なし。結果を JSON で返し、完了報告書でも再利用 |
| Excel 入出力 | `caxlsx`（出力）, `roo`（取込） | Ruby の定番 gem |
| 帳票テンプレート | YAML（`config/pm_templates/*.yml`）、管理画面で上書き可能 | 組織ごとの様式差分に対応 |

### A-3. 各プラグイン詳細

#### A-3.1 pm_grid（Excel ライク編集）

**データの流れ**
```
GET  /projects/:id/pm_grid?query_id=..&(標準クエリパラメータ)
       → IssueQuery で絞込み → 列定義（型・選択肢・編集可否）+ 行データを JSON で返す
POST /projects/:id/pm_grid/bulk_save
       body: { changes: [{id, lock_version, attrs}], creates: [{tmp_id, parent_id, attrs}] }
       → 1 行ずつ Issue#safe_attributes= で代入 → 保存（行ごとに成功/失敗を返す）
```

**ポイント**
- 編集可否は `issue.safe_attribute_names(user)` とワークフロー（`new_statuses_allowed_to`）から **行ごと** に算出してフロントへ渡す
- 保存は行単位のトランザクション。部分成功を許容し、失敗行は赤枠＋エラーメッセージ
- 貼り付けは Tabulator の clipboard（TSV）を使い、ユーザー名・ステータス名などの **表示名 → ID 変換** はサーバで実施（曖昧な値はエラーにする）
- 標準 REST API を使わず専用エンドポイントにする理由: 一括処理・列メタ情報・権限情報を 1 往復で扱うため

#### A-3.2 pm_wbs（チケットツリー / WBS）

**並び順の保持**
Redmine の親子は nested set（`lft`/`rgt`）で管理されるが、兄弟間の並び順はユーザーが制御できない。
独自テーブルで並び順を保持し、WBS 番号は表示時に算出する。

```
pm_wbs_positions
  issue_id   (PK, FK issues)
  position   integer   -- 同一親内での順序
  updated_at
```

**操作**
- D&D / インデント → `PATCH /projects/:id/pm_wbs/move { issue_id, parent_id, position }`
  → `parent_issue_id` を更新（標準のバリデーションで循環参照などを防止）＋ position 再採番
- 未登録チケットは「作成日順で末尾」とみなす（既存データにも即適用可能）
- ツリーは `pm_grid` と同じグリッド部品（Tabulator dataTree）で、セル編集も共通処理

#### A-3.3 pm_documents（計画書・完了報告書・週報）

```
pm_documents
  id, project_id, doc_type ('plan' | 'completion' | 'weekly' | 'gate'),
  title, status ('draft' | 'review' | 'approved'),
  template_key, template_version,
  content  (json)        -- セクションごとの入力値
  author_id, approved_by_id, approved_at, created_at, updated_at

pm_document_versions
  id, pm_document_id, version_no, content(json), resolved_auto_blocks(json),
  created_by_id, created_at  -- 承認時・明示保存時のスナップショット
```

**テンプレート定義例**
```yaml
# config/pm_templates/plan.yml
key: plan
name: プロジェクト計画書
sections:
  - key: overview
    title: 1. 概要・目的
    type: richtext
  - key: scope
    title: 2. スコープ
    type: table
    columns: [{key: item, title: 項目}, {key: in_out, title: 対象/対象外, type: select, options: [対象, 対象外]}]
  - key: members
    title: 4. 体制・役割
    type: auto
    source: project_members          # 自動転記ブロック
  - key: milestones
    title: 5. マイルストーン
    type: auto
    source: versions
  - key: quality_targets
    title: 7. 品質目標
    type: form
    fields:
      - {key: planned_bugs,   title: 予定不具合数, type: integer}   # 不具合曲線の計画線に使用
      - {key: target_bug_density, title: 目標バグ密度(件/KLOC), type: float}
      - {key: planned_tests,  title: 予定テスト件数, type: integer}
```

- 自動転記ブロック（`type: auto`）は表示時に最新値を算出し、承認時にスナップショットとして固定
- 権限: `view_pm_documents` / `edit_pm_documents` / `approve_pm_documents`（ロールに割当）
- 出力: 印刷 CSS（PDF はブラウザ印刷）、xlsx（caxlsx）

#### A-3.4 pm_quality（不具合曲線・品質メトリクス）

**算出**
- 対象: 設定で指定した「不具合」トラッカーのチケット（バージョン・検出工程等で絞込）
- 日次の累積検出数 = `created_on` ≤ 日付 の件数
- 日次の累積解決数 = 完了ステータスへ遷移した日（`journals` / `journal_details` の `status_id` 変更、なければ `closed_on`）≤ 日付 の件数
- 成長曲線フィッティング:
  - ゴンペルツ: `N(t) = K · exp(−b · exp(−c·t))`
  - ロジスティック: `N(t) = K / (1 + m · exp(−α·t))`
  - `K`（総不具合予測数）から 残存予測数 = K − 累積検出数、収束率 = 累積検出数 / K

```
pm_test_progresses           -- テスト消化（日次入力）
  id, project_id, version_id, date, planned, executed, passed, failed

pm_size_metrics              -- バグ密度・テスト密度の分母
  id, project_id, version_id, category_id(任意), metric ('kloc' | 'fp' | 'pages'), value
```

- 計画線: `pm_documents` 計画書の `quality_targets.planned_bugs` と期間から S 字の計画曲線を生成
- 集計は 1 プロジェクト数千件規模なら都度計算で十分。重くなったら `pm_snapshots` へ日次キャッシュ

#### A-3.5 pm_dashboard（EVM・要員負荷）

- 日次で `pm_snapshots(project_id, date, pv, ev, ac, remaining_hours, ...)` を記録（ECS スケジュールタスクで `rake pm:snapshot`）
  - 過去の PV/EV を後から正確に再現するのは難しいため、**スナップショットで履歴を残す** のが要点
- ウィジェット: SPI/CPI 推移、バーンダウン、遅延チケット、期限切れ課題・リスク、品質サマリ（pm_quality 連携）
- ポートフォリオ: 全プロジェクトの最新スナップショットを一覧（信号表示）

### A-4. 開発・テスト

- ローカル: `docker compose up` で Redmine（本番と同じイメージ）+ PostgreSQL を起動し、`plugins/` をボリュームマウント
- フロント: `frontend/` で `npm run dev`（ウォッチビルド → 各プラグイン `assets/` へ出力）
- テスト: `bin/rails redmine:plugins:test NAME=pm_grid`、E2E は Playwright
- CI: Redmine のバージョン行列（例: 6.0 / 6.1）でプラグインテスト → イメージビルド
