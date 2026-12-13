# Runbook（PoC フェーズ 1）

PoC 環境の起動・初期設定・停止・AI 接続の手順。構成の背景は [01 アーキテクチャ](01-architecture.md)。

## 0. 前提ツール

| 用途 | ツール |
|---|---|
| ローカル | Docker（Compose v2） |
| AWS | AWS CLI v2、[Session Manager plugin](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html)、Node.js 22+、Docker buildx（arm64 ビルドが可能なこと。Apple Silicon ならそのまま、x86 なら QEMU） |
| AI | Claude Code |

## 1. ローカルで動かす（AWS 不要）

```bash
docker compose -f docker/compose.yaml up -d --build
# 標準設定（トラッカー・ステータス・ワークフロー・カスタムフィールド・ロール）
docker compose -f docker/compose.yaml exec -u redmine redmine bin/rails runner -e production pm_seed/setup.rb
# 架空デモデータ（作り直すときは -e DEMO_RESET=1）
docker compose -f docker/compose.yaml exec -u redmine redmine bin/rails runner -e production pm_seed/demo.rb
```

- http://localhost:8080 （初期 `admin` / `admin`。ローカル以外では必ず変更）
- `demo.rb` の最後に ai-agent / PM ユーザーの API キーが表示される。**ローカル用。コミットしない**
- 片付け: `docker compose -f docker/compose.yaml down`（データも消すなら `-v`）

## 2. AWS へデプロイ（初回のみ）

```bash
export AWS_PROFILE=...            # 個人 AWS アカウント
export PM_ALERT_EMAIL=you@example.com   # 任意: 予算アラート
./scripts/init-secrets.sh          # SSM SecureString（DB パスワード等）を作成
cd infra && npm ci
npx cdk bootstrap                  # アカウント・リージョンで初回のみ
npx cdk deploy --all               # Redmine/Caddy イメージを arm64 でビルドして push
cd ..
```

- リージョンは既定 `ap-northeast-1`（`PM_REGION` で変更）
- データ EBS と S3 は `RETAIN`。`cdk destroy` しても残るので、完全に消すときは手動で削除する

## 3. 使う（毎回）

```bash
./scripts/up.sh          # 起動 → localhost:8080 にポートフォワード（Ctrl+C でトンネルのみ終了）
./scripts/seed.sh demo   # 初回のみ: 標準設定＋デモデータ（setup のみなら引数なし）
./scripts/down.sh        # バックアップ（pg_dump・添付 → S3）→ 停止
```

- 初回の admin パスワード: `aws ssm get-parameter --name /redmine-pm/admin-password --with-decryption --query Parameter.Value --output text`
- 停止し忘れても毎日 2:00 (JST) に自動停止（`infra/config.ts` の `autoStopCron`）
- Session Manager のアイドルタイムアウトで切れたら `up.sh` を再実行（起動済みならトンネルだけ張り直す）
- 週 1 回 EBS スナップショット（4 世代）、S3 のバックアップは 30 日で失効

## 4. Claude Code から接続する

リポジトリ直下の [`.mcp.json`](../.mcp.json) で OSS の [redmine-mcp-server](https://github.com/onozaty/redmine-mcp-server) を使う。
値は環境変数から読むので、キーはファイルに書かない。

```bash
export REDMINE_API_KEY=...        # Redmine の ai-agent ユーザーの API キー（個人設定 → APIアクセスキー）
# export REDMINE_URL=http://localhost:8080      # 既定値
# export REDMINE_MCP_READ_ONLY=false            # 書込を試すときだけ。既定は読取専用
claude                             # /mcp で redmine が connected になること
```

- 既定は **読取専用**、かつ `delete*` ツールは常に無効（[07 AI 連携](07-ai-integration.md) のガードレール）
- ai-agent ユーザーは「AIエージェント」ロール（削除・管理権限なし、担当者にならない）なので、書込を有効にしても Redmine 側で制限がかかる
- 引数の注意: `getIssues` の `project_id` 等は **文字列の配列**（例 `["3"]`）、`getWikiPage` は数値のプロジェクト ID を取る。識別子（`demo-inventory`）は使えないので、先に `getProjects` で ID を引く
- 自作の `pm-mcp`（集計・帳票）はフェーズ 2。Caddy の `/mcp` パスは予約済み

### 試す問い合わせ例（架空デモデータ）

- 「demo-inventory の未完了の不具合を重要度順に一覧して」
- 「WBS で予定終了日を過ぎて未完了のタスクと担当者は？」
- 「担当者・期日・WBS番号が欠けているチケットを探して」（デモに 1 件わざと仕込んである）
- 「結合テストの不具合の週別検出数・解決数を出して」

## 5. トラブルシュート

| 症状 | 確認 |
|---|---|
| `up.sh` でタスクが起動しない | ECS コンソールのサービスイベント。Spot 容量不足なら `infra/config.ts` の `instanceTypes` を増やす / `useSpot: false` |
| インスタンスは起動するがタスクが配置されない | UserData の EBS アタッチ失敗（別 AZ・前のインスタンスがまだ保持）。`/var/log/cloud-init-output.log` を SSM セッションで確認 |
| 502 | Redmine 起動中（初回はマイグレーションで数分）。CloudWatch Logs `redmine` を確認 |
| `seed.sh` で admin パスワードが変わらない | `init-secrets.sh` 未実行（SSM に `admin-password` が無い） |
