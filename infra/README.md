# infra

AWS CDK (TypeScript) によるインフラ定義。設計は [docs/01-architecture.md](../docs/01-architecture.md)、手順は [docs/runbook.md](../docs/runbook.md)。

| ファイル | 内容 |
|---|---|
| `config.ts` | インスタンスタイプ・Spot・自動停止時刻・予算などの設定値（職場構成へはここと各スタックを差し替え） |
| `lib/network-stack.ts` | VPC（1 AZ・Public のみ・NAT なし）、SG（インバウンドなし・443 アウトのみ） |
| `lib/data-stack.ts` | データ EBS・バックアップ S3（RETAIN）、DLM 週次スナップショット |
| `lib/compute-stack.ts` | ECS on EC2（t4g.small Spot, ASG 0〜1）、タスク定義（postgres / redmine / caddy, host ネットワーク） |
| `lib/ops-stack.ts` | 自動停止スケジュール、予算アラート |

```bash
npm ci
npm test          # スナップショット無しのアサーションテスト
npx cdk synth     # AWS 認証なしでも合成可能
npx cdk deploy --all
```
