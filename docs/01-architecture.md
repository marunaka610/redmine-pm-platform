# 01. AWS アーキテクチャ・コスト

> 価格は 2026 年 12 月時点の東京リージョン公開価格をもとにした **概算** です（1 USD = 150 円換算）。実装前に AWS Pricing Calculator で再確認すること。

## 1. 前提（PoC の条件）

| 条件 | 内容 | 設計への影響 |
|---|---|---|
| 利用者 | 本人＋AI（ローカル PC の Claude Code）のみ。休日に使う | **使う時だけ起動** する運用にでき、費用の大半を削れる |
| AI 連携の検証範囲 | Claude Code のみ。Amazon Quick は職場で検証（接続設計のみ用意） | MCP をインターネットに公開する必要がない |
| ドメイン | なし | 公開 HTTPS（Let's Encrypt 等）を前提にしない |
| 公開 | しない（自宅回線は IP が変わるため IP 制限も現実的でない） | **インバウンド全閉** ＋ **SSM Session Manager のポートフォワード** でアクセス（[ADR-0005](adr/0005-private-access-via-ssm-port-forwarding.md)） |
| 職場での想定 | イントラから Site-to-Site VPN で AWS へ接続 | PoC も「インターネットに公開しないプライベート構成」で作り、職場構成と考え方を揃える |

## 2. コスト最小化の考え方

| よくある構成要素 | 月額目安 | 本構成での代替 | 代替後 |
|---|---|---|---|
| ALB | 約 $20〜 | **使わない**。Caddy（HTTP のパス振り分けのみ）をコンテナで同居 | $0 |
| NAT Gateway | 約 $45〜 | **使わない**。Public Subnet に置きアウトバウンドのみ許可（インバウンド全閉） | $0 |
| VPN（Client VPN / Site-to-Site） | 約 $35〜75 | **使わない**。SSM ポートフォワードで暗号化トンネル | $0 |
| RDS (db.t4g.micro) | 約 $19〜 | **DB はコンテナ**（PostgreSQL）＋永続 EBS＋S3 への日次ダンプ | $0（EBS に含む） |
| Secrets Manager | $0.40/件 | **SSM Parameter Store (SecureString, 標準)** | $0 |
| Route 53 / ドメイン / Elastic IP | 約 $4〜 | **使わない**（アクセスはインスタンス ID 指定のトンネル） | $0 |
| EC2 常時稼働 | t4g.small 約 $16 | **使う時だけ起動**（`scripts/up.sh` / `down.sh`）＋ 消し忘れ防止の自動停止 | 約 $1 |

## 3. 構成図

```
 自宅 PC                                      ap-northeast-1 / VPC (1 AZ, Public Subnet, NAT なし)
┌─────────────────────┐                     ┌───────────────────────────────────────────────────────┐
│ ブラウザ             │ http://localhost:8080│ ASG (desired 0/1, スポット or オンデマンド)              │
│ Claude Code ─ MCP ──┼──▶ aws ssm          │  └ EC2 t4g.small (ECS-optimized AL2023 arm64)          │
│                     │   start-session ═══════▶   SG: インバウンド全閉 / アウトバウンド 443 のみ      │
│                     │   (ポートフォワード)  │      ├ ルート EBS gp3 30GB（使い捨て）                  │
└─────────────────────┘                     │      └ データ EBS gp3 10GB（永続, 起動時アタッチ → /data）│
                                            │                                                       │
                                            │  ECS Task (network mode: host)                        │
                                            │   ├ caddy    :8080  /    -> redmine:3000              │
                                            │   │                 /mcp -> pm-mcp:8081               │
                                            │   ├ redmine  :3000 (Puma)                             │
                                            │   ├ pm-mcp   :8081 (自作 MCP, フェーズ 2)              │
                                            │   └ postgres :5432 (localhost のみ)                    │
                                            └───────────────────────────────────────────────────────┘
 ECR / S3（バックアップ） / SSM Parameter Store / CloudWatch Logs / DLM（スナップショット）
 EventBridge Scheduler（毎日深夜に desired=0 へ: 消し忘れ防止） / AWS Budgets
```

### 主要な設計判断

| 項目 | 判断 | 理由 |
|---|---|---|
| コンピュート | ECS on EC2、単一インスタンス | 要件指定。Fargate より安く、1 台に全コンテナを集約できる |
| CPU アーキ | arm64 (Graviton) | 同等性能で x86 より約 2 割安。Redmine/PostgreSQL/Caddy 公式イメージは arm64 対応 |
| インスタンスタイプ | t4g.small (2 vCPU / 2 GiB) | Redmine(Puma) 300〜500MB + PostgreSQL 150〜250MB + OS/ECS エージェントで 2GiB に収まる |
| 稼働方式 | **使う時だけ起動**（ASG の desired を 0/1 で切替） | 休日のみ利用の PoC。停止中は EC2・ルート EBS・パブリック IPv4 が課金されない |
| 購入方式 | スポット優先（設定でオンデマンドに切替） | 稼働時間が短いため差は小さいが、安い方を既定にする |
| アクセス | **SSM Session Manager ポートフォワード** | インバウンド全閉・ドメイン不要・TLS 不要（トンネルが暗号化）・追加費用なし |
| 入口 | Caddy で `/` と `/mcp` をパス振り分け | トンネル 1 本で画面・REST API・MCP をまとめて使える。職場の ALB パスルーティングと同じ考え方 |
| アウトバウンド | パブリック IPv4 を自動割当（稼働中のみ課金）、SG は 443 のみ | ECR・SSM・CloudWatch への接続に必要。VPC エンドポイント（1 個 約 $10/月〜）より安い |
| DB | PostgreSQL コンテナ + 永続 EBS | RDS 固定費を回避。バックアップは pg_dump（S3）＋ EBS スナップショット |
| 永続化 | データ専用 EBS を AZ 固定で作成し、起動時にアタッチ | インスタンスを毎回作り直してもデータを保持（[ADR-0002](adr/0002-persistent-data-volume-for-spot.md)） |
| 秘密情報 | SSM Parameter Store SecureString → ECS の `secrets` で注入 | Secrets Manager の費用を回避 |
| ネットワークモード | host | コンテナ間は localhost で通信。awsvpc の ENI 制限を回避 |

### 起動時処理（EC2 UserData）

1. IMDSv2 でインスタンス情報取得
2. `aws ec2 attach-volume` でデータ EBS をアタッチ → 未フォーマットなら mkfs → `/data` にマウント
3. スワップファイル（1〜2GB）作成 — メモリ逼迫時の OOM 回避
4. `/etc/ecs/ecs.config` に `ECS_CLUSTER`、`ECS_ENABLE_SPOT_INSTANCE_DRAINING=true` を設定

### 利用手順（イメージ）

```bash
# 起動（ASG を 1 台にし、ECS タスクが healthy になるまで待ってからトンネルを張る）
./scripts/up.sh
#   内部: aws autoscaling set-desired-capacity ... 1
#         aws ssm start-session --target <instance-id> \
#           --document-name AWS-StartPortForwardingSession \
#           --parameters portNumber=8080,localPortNumber=8080
# → ブラウザ / Claude Code から http://localhost:8080 を利用

# 停止（ASG を 0 台に。データ EBS は残る）
./scripts/down.sh
```

- 起動にはインスタンス作成〜Redmine 起動で数分かかる
- ローカル PC に AWS CLI と Session Manager プラグインが必要
- Session Manager のアイドルタイムアウト（既定 20 分、最大 60 分）を設定で延ばす。切れたら `up.sh` を再実行するとトンネルだけ張り直す

## 4. CDK スタック構成（TypeScript）

| スタック | 主なリソース | 削除ポリシー |
|---|---|---|
| `NetworkStack` | VPC（1 AZ, Public Subnet, NAT なし）, Security Group（インバウンドなし, アウトバウンド 443） | - |
| `DataStack` | データ EBS, S3（バックアップ, ライフサイクル）, DLM ポリシー（SSM SecureString は CFn で作れないため `scripts/init-secrets.sh` で作成） | **RETAIN**（誤削除防止） |
| `ComputeStack` | ECS Cluster, ASG（Launch Template, UserData）, Capacity Provider, Task Definition, Service。イメージは CDK アセット（ブートストラップの ECR）。バックアップは `down.sh` が SSM Run Command で実行 | DESTROY 可 |
| `OpsStack` | EventBridge Scheduler（深夜に desired=0）, Budgets（メール通知） | DESTROY 可 |

職場向けには `NetworkStack` / `ComputeStack` を差し替える想定（Private Subnet・内部 ALB・RDS 等。[08](08-poc-and-adoption.md#5-poc-構成と職場導入構成の差分)）。

```ts
// 例: infra/config/poc.ts
export const config = {
  region: 'ap-northeast-1',
  az: 'ap-northeast-1a',
  instanceTypes: ['t4g.small'],
  useSpot: true,
  dataVolumeGiB: 10,
  autoStopCron: 'cron(0 2 * * ? *)',  // 毎日 2:00 JST に停止（消し忘れ防止）
  // 職場向け: 平日日中のみ稼働（PoC でもこの設定でスケジュール機能を検証できる）
  // schedule: { startCron: 'cron(50 7 ? * MON-FRI *)', stopCron: 'cron(0 20 * * ? *)', timezone: 'Asia/Tokyo' },
  logRetentionDays: 7,
};
```

## 5. 概算費用（月額）

> 職場導入時の構成別試算・費用対効果は [09 料金見積もり](09-cost-estimate.md) を参照。

| 項目 | 単価（東京） | **A: 使う時だけ（月 40h）** | B: スポット 24/7 | C: オンデマンド 24/7 |
|---|---|---|---|---|
| EC2 t4g.small | OD $0.0216/h, スポット 約 $0.007/h（変動） | $0.3〜0.9 | $5.1 | $15.8 |
| EBS ルート gp3 30GB | $0.096/GB-月（稼働中のみ存在） | $0.2 | $2.9 | $2.9 |
| EBS データ gp3 10GB | $0.096/GB-月 | $1.0 | $1.0 | $1.0 |
| パブリック IPv4 | $0.005/h（稼働中のみ） | $0.2 | $3.7 | $3.7 |
| EBS スナップショット・S3・ECR | 少量 | 約 $0.7 | 約 $0.7 | 約 $0.7 |
| CloudWatch Logs | $0.76/GB 取込 | 約 $0.1 | 約 $0.3 | 約 $0.3 |
| **合計** | | **約 $3（約 450 円）** | **約 $14（約 2,000 円）** | **約 $24（約 3,700 円）** |

- PoC は **A** を既定とする。B/C は職場向け試算の参考値
- Claude Code の利用料は含めない
- 長期常時稼働にする場合は Compute Savings Plans でオンデマンドを約 3〜4 割削減可能

## 6. 運用

| 項目 | 方式 |
|---|---|
| バックアップ | 停止前（`down.sh`）と日次（稼働中のみ）に pg_dump + 添付ファイルを S3 へ（30 日保持）／週次でデータ EBS スナップショット（4 世代） |
| リストア | 手順書化し、ローカル docker compose で定期的に復元テスト |
| 監視 | ECS コンテナヘルスチェック。常時稼働ではないため外形監視は行わない |
| 更新 | GitHub Actions: イメージビルド（arm64）→ ECR push → `cdk deploy`。OIDC で AWS 認証（長期キー不要） |
| セキュリティ | インバウンド全閉、IMDSv2 必須、SSH 無効、Session Manager の利用は IAM で本人のみに限定、Redmine 管理者は 2 要素認証 |
| コスト監視 | AWS Budgets で月 $10 にアラート（`infra/config.ts` の `monthlyBudgetUsd`）（消し忘れの検知） |

## 7. 代替案（比較用）

| 案 | 月額目安 | 判断 |
|---|---|---|
| Tailscale 等のメッシュ VPN（無料プラン） | $0 | ブラウザから使いやすく有力な代替。ただし外部 SaaS 依存のため既定にはしない |
| AWS Site-to-Site VPN（職場と同方式） | 約 $36（$0.048/h） | 職場構成の事前確認として **数時間だけ** 張る価値はある（時間課金）。自宅ルーターの IPsec 対応が必要 |
| AWS Client VPN | 約 $75〜 | 高い |
| ドメイン取得 + Caddy で HTTPS 公開 | 約 $2〜/月 | 公開の手間・リスクがあり不要 |
| ECS Fargate + ALB + RDS | $60〜 | 固定費が高い |
| SQLite で DB コンテナも省略 | -$0 | 同時書込に弱く、Redmine 本番用途では非推奨 |
