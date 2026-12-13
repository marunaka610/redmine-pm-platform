# 01. AWS アーキテクチャ・コスト

> 価格は 2026 年 12 月時点の東京リージョン公開価格をもとにした **概算** です（1 USD = 150 円換算）。実装前に AWS Pricing Calculator で再確認すること。

## 1. コスト最小化の考え方

月額費用の大半は「常時課金される固定費」で決まる。よくある Redmine 構成の固定費を順に削る。

| よくある構成要素 | 月額目安 | 本構成での代替 | 代替後 |
|---|---|---|---|
| ALB | 約 $20〜 | **使わない**。EC2 上の Caddy で TLS 終端 | $0 |
| NAT Gateway | 約 $45〜 | **使わない**。Public Subnet に EC2 を置き、SG で絞る | $0 |
| RDS (db.t4g.micro) | 約 $15〜 | **DB はコンテナ**（PostgreSQL）＋永続 EBS＋S3 への日次ダンプ | $0（EBS に含む） |
| Secrets Manager | $0.40/件 | **SSM Parameter Store (SecureString, 標準)** | $0 |
| EC2 (x86, オンデマンド) | t3.small 約 $20 | **Graviton (t4g.small)**＋**スポット**＋（任意で）**夜間休日停止** | 約 $2〜6 |
| Container Insights / 詳細監視 | 数 $ | 使わない。EC2 ステータスチェックアラーム（無料枠）のみ | $0 |

## 2. 構成図

```
ap-northeast-1 / VPC (1 AZ, Public Subnet のみ, NAT なし)
┌───────────────────────────────────────────────────────────────────────────┐
│ Auto Scaling Group (min=max=1, スポット優先: t4g.small / 代替タイプ)        │
│  └ EC2 (ECS-optimized AL2023 arm64)  ← Elastic IP を起動時に自動付替え       │
│      ├ ルート EBS gp3 30GB（使い捨て）                                      │
│      └ データ EBS gp3 10GB（永続・起動時に自動アタッチ → /data）            │
│          ├ /data/postgres   ├ /data/redmine/files   └ /data/caddy (証明書) │
│                                                                           │
│  ECS Cluster ─ Service (desired=1) ─ Task (network mode: host)            │
│      ├ caddy     :80/:443  → localhost:3000                                │
│      ├ redmine   :3000 (Puma)                                              │
│      ├ pm-mcp    :8080 (MCP server, caddy /mcp -> here)                    │
│      └ postgres  :5432 (localhost のみ)                                    │
│  ECS Scheduled Task (EventBridge, 日次) : pg_dump + files → S3            │
└───────────────────────────────────────────────────────────────────────────┘
 ECR（Redmine カスタムイメージ） / S3（バックアップ, ライフサイクル）
 SSM Parameter Store（DB パスワード, SECRET_KEY_BASE, SMTP 認証情報）
 CloudWatch Logs（保持 7〜14 日） / DLM（データ EBS の週次スナップショット）
 EventBridge Scheduler（任意: 平日夜間・休日に ASG を 0 台へ）
 Cognito（M2M クライアント: Amazon Quick → pm-mcp の OAuth トークン発行）
 AWS Budgets（月額アラート, 無料枠内）
```

### 主要な設計判断

| 項目 | 判断 | 理由 |
|---|---|---|
| コンピュート | ECS on EC2、単一インスタンス | 要件指定。Fargate より安く、1 台に全コンテナを集約できる |
| CPU アーキ | arm64 (Graviton) | 同等性能で x86 より約 2 割安。Redmine/PostgreSQL/Caddy 公式イメージは arm64 対応 |
| インスタンスタイプ | t4g.small (2 vCPU / 2 GiB) | Redmine(Puma) 300〜500MB + PostgreSQL 150〜250MB + OS/ECS エージェントで 2GiB に収まる。t4g.micro (1GiB) はスワップ前提で不安定になりやすい |
| 購入方式 | スポット優先（オンデマンドへ切替可能なパラメータ） | t4g.small はスポットで概ね 6〜7 割引。中断時は ASG が自動で再作成 |
| ネットワークモード | host | ポートマッピング不要、コンテナ間は localhost で通信。awsvpc の ENI 制限を回避 |
| DB | PostgreSQL コンテナ + 永続 EBS | RDS 固定費を回避。バックアップは pg_dump（S3）＋ EBS スナップショットの二重化 |
| 永続化 | **データ専用 EBS を AZ 固定で作成し、起動時にアタッチ** | スポット中断・インスタンス入替でもデータを保持。ルートボリュームは使い捨て |
| TLS | Caddy（Let's Encrypt 自動取得・更新） | ALB + ACM の代替。証明書は /data/caddy に保存しレート制限を回避 |
| 公開 IP | Elastic IP を起動時に関連付け | インスタンス入替後も DNS を変更不要。※パブリック IPv4 は $0.005/h 課金 |
| AI 連携 | 自作 MCP サーバーを同じタスクに同居、`/mcp` パスで公開 | Amazon Quick はリモート MCP のみ対応のため公開 HTTPS が必要。追加費用ほぼなし（[ADR-0004](adr/0004-own-mcp-server-with-oauth.md)） |
| ログイン | SSM Session Manager | SSH ポートを開けない。踏み台不要 |
| 秘密情報 | SSM Parameter Store SecureString → ECS の `secrets` で注入 | Secrets Manager の費用を回避 |
| デプロイ | minimumHealthyPercent=0 / maximumPercent=100 | 1 台なので数十秒の停止を許容（業務時間外にデプロイ） |

### 起動時処理（EC2 UserData）

1. IMDSv2 でインスタンス情報取得
2. `aws ec2 attach-volume` でデータ EBS をアタッチ → 未フォーマットなら mkfs → `/data` にマウント
3. `aws ec2 associate-address` で Elastic IP を関連付け
4. スワップファイル（1〜2GB）作成 — メモリ逼迫時の OOM 回避
5. `/etc/ecs/ecs.config` に `ECS_CLUSTER`、`ECS_ENABLE_SPOT_INSTANCE_DRAINING=true` を設定

> データ EBS は特定 AZ に存在するため、ASG・サブネットは **同一 AZ に固定** する。AZ 障害時は「最新スナップショットから別 AZ に復元」する手順書で対応（RTO 数十分〜を許容）。

## 3. CDK スタック構成（TypeScript）

| スタック | 主なリソース | 削除ポリシー |
|---|---|---|
| `NetworkStack` | VPC（1 AZ, Public Subnet, NAT なし）, Security Group（80/443 のみ, 任意で接続元 IP 制限） | - |
| `DataStack` | データ EBS, Elastic IP, S3（バックアップ, ライフサイクル）, ECR, SSM パラメータ, DLM ポリシー | **RETAIN**（誤削除防止） |
| `ComputeStack` | ECS Cluster, ASG（Launch Template, UserData）, Capacity Provider, Task Definition, Service, Scheduled Task（バックアップ） | DESTROY 可 |
| `AiStack` | Cognito ユーザープール（M2M アプリクライアント, リソースサーバー/スコープ）, AI 用 SSM パラメータ | DESTROY 可 |
| `OpsStack` | CloudWatch Alarm（StatusCheckFailed）, SNS（メール）, Budgets, EventBridge Scheduler（夜間停止, 任意） | DESTROY 可 |

設定値は `cdk.json` の context（または `config/*.ts`）で環境ごとに切替:

```ts
// 例: infra/config/prod.ts
export const config = {
  region: 'ap-northeast-1',
  az: 'ap-northeast-1a',
  instanceTypes: ['t4g.small'],     // スポット代替候補を追加可
  useSpot: true,
  dataVolumeGiB: 10,
  domainName: 'redmine.example.com',
  allowedCidrs: ['0.0.0.0/0'],      // 社内 IP に絞ることを推奨
  businessHoursOnly: false,          // true で平日 8-22 時のみ稼働
  logRetentionDays: 14,
};
```

## 4. 概算費用（月額）

| 項目 | 単価（東京） | A: スポット 24/7 | B: スポット 平日日中のみ | C: オンデマンド 24/7 |
|---|---|---|---|---|
| EC2 t4g.small | OD $0.0216/h, スポット 約 $0.007/h（変動） | $5.1 | $1.8 (約 260h) | $15.8 |
| EBS ルート gp3 30GB | $0.096/GB | $2.9 | $2.9 ※ | $2.9 |
| EBS データ gp3 10GB | $0.096/GB | $1.0 | $1.0 | $1.0 |
| パブリック IPv4 (EIP) | $0.005/h | $3.7 | $3.7 ※ | $3.7 |
| EBS スナップショット・S3・ECR | 少量 | 約 $0.7 | 約 $0.7 | 約 $0.7 |
| CloudWatch Logs | $0.76/GB 取込 | 約 $0.3 | 約 $0.2 | 約 $0.3 |
| Route 53 ホストゾーン（任意） | $0.50 | $0.5 | $0.5 | $0.5 |
| Cognito M2M トークン発行 | 従量（少額・要確認） | 約 $0〜1 | 約 $0〜1 | 約 $0〜1 |
| **合計** | | **約 $14（約 2,100 円）** | **約 $11（約 1,600 円）** | **約 $25（約 3,700 円）** |

※ 停止中もルート EBS（ASG で 0 台にすると削除されるため、B では実際はより安くなる）・EIP（未関連付けでも課金）は課金される。

その他:
- ドメイン取得費（年 $10〜 程度）、SES 送信（$0.10/1,000 通）は別途
- 長期利用が確定したら Compute Savings Plans でオンデマンドを約 3〜4 割削減可能
- 新規アカウントの無料利用枠（クレジット）があればさらに低減
- Amazon Quick・Claude Code の利用料は本インフラ費用に含めない（各サービスのプランによる）

## 5. 運用

| 項目 | 方式 |
|---|---|
| バックアップ | 日次: pg_dump + 添付ファイルを S3 へ（30 日保持、以降削除）／週次: データ EBS スナップショット（4 世代） |
| リストア | 手順書化し、ステージング（ローカル docker compose）で定期的に復元テスト |
| 監視 | EC2 ステータスチェック失敗 → SNS メール。Caddy/Redmine のヘルスチェックは ECS コンテナヘルスチェック |
| 更新 | GitHub Actions: イメージビルド（arm64）→ ECR push → `cdk deploy`。OIDC で AWS 認証（長期キー不要） |
| 公開範囲 | Redmine 画面・REST API は接続元 IP 制限可。`/mcp` は Amazon Quick から到達できる必要があるため IP 制限せず OAuth 必須＋レート制限（Caddy でパス単位に制御） |
| セキュリティ | IMDSv2 必須、SSH 無効、SG 最小、Redmine 管理者は 2 要素認証必須、OS パッチは AMI 更新（インスタンス入替）で適用 |
| コスト監視 | AWS Budgets で月 $20 / $30 にアラート |

## 6. 代替案（不採用だが比較用）

| 案 | 月額目安 | 不採用理由 |
|---|---|---|
| ECS Fargate + ALB + RDS | $60〜 | 固定費が高い |
| ECS on EC2 + ALB + RDS | $50〜 | 同上 |
| Lightsail 単体 | $7〜 | 安いが要件（ECS/CDK）外、IaC・拡張性が弱い |
| SQLite で DB コンテナも省略 | -$0 | 同時書込に弱く、Redmine 本番用途では非推奨 |
