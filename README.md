# redmine-pm-platform

AWS CDK で **ECS on EC2** 上に Redmine を構築し、既存プラグインとカスタムプラグインを組み合わせて
**システム開発のプロジェクトマネジメント基盤** を作るためのリポジトリです。

- インフラ方針: **月額コストの最小化**（ALB・NAT Gateway・RDS を使わない単一インスタンス構成）
- アプリ方針: Redmine 標準機能 + 実績ある既存プラグイン + 足りない部分をカスタムプラグインで補う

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
| ADR | [docs/adr/](docs/adr/) | 主要な設計判断の記録 |

## リポジトリ構成（予定）

```
redmine-pm-platform/
├── docs/                # 構想・設計ドキュメント
├── infra/               # AWS CDK (TypeScript)
├── docker/              # Redmine カスタムイメージ（プラグイン同梱）, Caddy, バックアップ
├── plugins/             # カスタムプラグイン（Redmine plugin 単位）
└── .github/workflows/   # イメージビルド・cdk deploy（予定）
```
