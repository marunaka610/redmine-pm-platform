# redmine-pm-platform

AWS CDK で **ECS on EC2** 上に Redmine を構築し、既存プラグインとカスタムプラグインを組み合わせて
**システム開発のプロジェクトマネジメント基盤** を作るためのリポジトリです。

- 位置づけ: **職場導入に向けた個人 PoC**（社外秘情報は含めない）。成果をもとに職場のリーダー陣へ提案する
- 中心テーマ: **AI から Redmine API を使い、PM の管理負荷を下げる**（PoC は Claude Code で検証、職場では Amazon Quick も想定）
- アクセス: **インターネットに公開しない**（SSM ポートフォワード。職場はイントラ＋Site-to-Site VPN 想定）
- インフラ方針: **月額コストの最小化**（ALB・NAT Gateway・RDS を使わない単一インスタンス構成）
- アプリ方針: Redmine 標準機能 + 既存プラグイン + カスタムプラグイン。すべての機能を API ファーストで作る

> 現在は **構想フェーズ** です。まず `docs/` で構想・機能を固め、その後 `infra/`・`docker/`・`plugins/` を実装します。

## ドキュメント

| # | ドキュメント | 内容 |
|---|---|---|
| 00 | [構想](docs/00-concept.md) | 目的・スコープ・全体像・前提 |
| 01 | [AWS アーキテクチャ・コスト](docs/01-architecture.md) | CDK 構成、最低価格を狙う設計、概算費用 |
| 02 | [機能検討](docs/02-features.md) | PM 機能の一覧・優先度・要件 |
| 03 | [既存プラグイン候補](docs/03-existing-plugins.md) | 採用候補と評価観点 |
| 04 | [カスタムプラグイン設計](docs/04-custom-plugins.md) | グリッド編集・WBS ツリー・帳票・不具合曲線など |
| 05 | [Redmine 標準設定（トラッカー・カスタムフィールド）](docs/05-redmine-config.md) | PM 用のデータ設計 |
| 06 | [ロードマップ](docs/06-roadmap.md) | フェーズ分割と未決事項 |
| 07 | [AI 連携](docs/07-ai-integration.md) | Amazon Quick / Claude Code × MCP × Redmine API、ガードレール、ユースケース |
| 08 | [PoC の進め方と職場導入](docs/08-poc-and-adoption.md) | 評価項目、プレゼン構成、PoC と職場構成の差分 |
| 09 | [料金見積もり](docs/09-cost-estimate.md) | PoC と職場導入（構成別）の月額試算、費用対効果の枠組み |
| - | [プレゼン（Marp）](docs/presentation/) | 職場リーダー陣向け提案スライドの想定 |
| ADR | [docs/adr/](docs/adr/) | 主要な設計判断の記録（0001 単一EC2 / 0002 永続EBS / 0003 Tabulator / 0004 自作MCP / 0005 SSMポートフォワード） |

## リポジトリ構成（予定）

```
redmine-pm-platform/
├── docs/                # 構想・設計ドキュメント
├── infra/               # AWS CDK (TypeScript)
├── docker/              # Redmine カスタムイメージ（プラグイン同梱）, Caddy, バックアップ
├── plugins/             # カスタムプラグイン（Redmine plugin 単位）
├── mcp/                 # 自作 MCP サーバー pm-mcp（TypeScript）
├── .claude/skills/      # Claude Code 用スキル（週報作成など）
└── .github/workflows/   # イメージビルド・cdk deploy（予定）
```
