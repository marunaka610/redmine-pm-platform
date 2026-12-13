# redmine-pm-platform

AWS CDK で **ECS on EC2** 上に Redmine を構築し、AI（MCP 経由）と組み合わせて
**システム開発のプロジェクト管理の状態を、AI が読み書きできる基盤** を作るためのリポジトリです。

- 位置づけ: **職場導入に向けた個人 PoC**（社外秘情報は含めない）。成果をもとに職場のリーダー陣へ提案する
- 中心テーマ: **AI から Redmine API を使い、PM の管理負荷を下げる**（PoC は Claude Code で検証、職場では Amazon Quick も想定）
- アクセス: **インターネットに公開しない**（SSM ポートフォワード。職場はイントラ＋Site-to-Site VPN 想定）
- インフラ方針: **月額コストの最小化**（ALB・NAT Gateway・RDS を使わない単一インスタンス構成）
- アプリ方針: **カスタマイズ最小限**。Redmine は標準機能＋設定で使い、集計・計算・点検などのロジックは自作 MCP サーバー（Redmine の外）に置く。UI の弱さは AI を入口にして補う

> 現在は **構想フェーズ** です。まず `docs/` で構想・機能を固め、その後 `infra/`・`docker/`・`plugins/` を実装します。

## ドキュメント

| # | ドキュメント | 内容 |
|---|---|---|
| 00 | [構想](docs/00-concept.md) | 目的・スコープ・全体像・前提 |
| 01 | [AWS アーキテクチャ・コスト](docs/01-architecture.md) | CDK 構成、最低価格を狙う設計、概算費用 |
| 02 | [機能検討](docs/02-features.md) | PM 機能の一覧・優先度・要件 |
| 03 | [既存プラグイン候補](docs/03-existing-plugins.md) | 採用候補と評価観点 |
| 04 | [カスタマイズ方針と拡張設計](docs/04-custom-plugins.md) | 階層（標準設定 / MCP / 既存プラグイン / UI プラグイン）、MCP に置くロジック、UI プラグイン設計案（付録） |
| 05 | [Redmine 標準設定（トラッカー・カスタムフィールド）](docs/05-redmine-config.md) | PM 用のデータ設計 |
| 06 | [ロードマップ](docs/06-roadmap.md) | フェーズ分割と未決事項 |
| 07 | [AI 連携](docs/07-ai-integration.md) | Amazon Quick / Claude Code × MCP × Redmine API、ガードレール、ユースケース |
| 08 | [PoC の進め方と職場導入](docs/08-poc-and-adoption.md) | 評価項目、プレゼン構成、PoC と職場構成の差分 |
| 09 | [料金見積もり](docs/09-cost-estimate.md) | PoC と職場導入（構成別）の月額試算、費用対効果の枠組み |
| 10 | [なぜ Redmine か](docs/10-why-redmine.md) | AI 連携できる状態管理の条件と、Jira / Backlog / GitHub 等との比較 |
| - | [Runbook](docs/runbook.md) | ローカル起動・AWS デプロイ・up/down・Claude Code 接続の手順 |
| - | [プレゼン（Marp）](docs/presentation/) | 職場リーダー陣向け提案スライドの想定 |
| ADR | [docs/adr/](docs/adr/) | 主要な設計判断の記録（0001 単一EC2 / 0002 永続EBS / 0003 Tabulator / 0004 自作MCP / 0005 SSMポートフォワード / 0006 カスタマイズ最小限） |

## リポジトリ構成

```
redmine-pm-platform/
├── docs/                # 構想・設計ドキュメント
├── infra/               # AWS CDK (TypeScript) 4 スタック
├── docker/              # Redmine イメージ, Caddy, ローカル用 compose
├── scripts/             # init-secrets / up / down / seed（AWS 運用）
├── seed/                # 標準設定（rails runner）・Wiki テンプレート・デモデータ
├── plugins/             # UI プラグイン（パイロット後に必要なものだけ）
├── mcp/                 # 自作 MCP サーバー pm-mcp（フェーズ 2）
├── .mcp.json            # Claude Code → Redmine（OSS redmine-mcp-server, 読取専用既定）
├── .claude/skills/      # Claude Code 用スキル（週報作成など）
└── .github/workflows/   # イメージビルド・cdk deploy（予定）
```
