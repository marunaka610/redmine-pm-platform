# 04. カスタムプラグイン設計

## 1. 構成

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

## 2. 技術選定

| 領域 | 選定 | 理由 |
|---|---|---|
| サーバ | Redmine プラグイン（Rails）。コアへのパッチは `prepend` で最小限 | Redmine 標準の権限・ワークフロー・クエリを再利用できる |
| フロントエンド | TypeScript + Vite でビルドし、プラグインの `assets/` に配置 | Redmine 本体の jQuery/Sprockets に依存せず独立して開発できる |
| グリッド | **Tabulator**（MIT） | セル編集・クリップボード（Excel 貼り付け）・範囲選択・Undo・**ツリーデータ**・仮想スクロールを OSS で網羅。AG Grid はツリーが有償版、Handsontable は商用ライセンスが必要 |
| グラフ | **Apache ECharts**（Apache-2.0） | 累積曲線・複合グラフ・画像出力が容易。軽量にしたい場合は Chart.js |
| 曲線フィッティング | サーバ側 Ruby で実装（非線形最小二乗: ガウス・ニュートン / LM 法） | 外部依存なし。結果を JSON で返し、完了報告書でも再利用 |
| Excel 入出力 | `caxlsx`（出力）, `roo`（取込） | Ruby の定番 gem |
| 帳票テンプレート | YAML（`config/pm_templates/*.yml`）、管理画面で上書き可能 | 組織ごとの様式差分に対応 |

## 3. 各プラグイン詳細

### 3.1 pm_grid（Excel ライク編集）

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

### 3.2 pm_wbs（チケットツリー / WBS）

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

### 3.3 pm_documents（計画書・完了報告書・週報）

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

### 3.4 pm_quality（不具合曲線・品質メトリクス）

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

### 3.5 pm_dashboard（EVM・要員負荷）

- 日次で `pm_snapshots(project_id, date, pv, ev, ac, remaining_hours, ...)` を記録（ECS スケジュールタスクで `rake pm:snapshot`）
  - 過去の PV/EV を後から正確に再現するのは難しいため、**スナップショットで履歴を残す** のが要点
- ウィジェット: SPI/CPI 推移、バーンダウン、遅延チケット、期限切れ課題・リスク、品質サマリ（pm_quality 連携）
- ポートフォリオ: 全プロジェクトの最新スナップショットを一覧（信号表示）

## 4. 開発・テスト

- ローカル: `docker compose up` で Redmine（本番と同じイメージ）+ PostgreSQL を起動し、`plugins/` をボリュームマウント
- フロント: `frontend/` で `npm run dev`（ウォッチビルド → 各プラグイン `assets/` へ出力）
- テスト: `bin/rails redmine:plugins:test NAME=pm_grid`、E2E は Playwright
- CI: Redmine のバージョン行列（例: 6.0 / 6.1）でプラグインテスト → イメージビルド
