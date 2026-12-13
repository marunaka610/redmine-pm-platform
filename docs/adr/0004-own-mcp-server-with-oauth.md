# ADR-0004: 自作 MCP サーバー pm-mcp を同一 EC2 で動かす（Quick 連携は職場で段階追加）

- ステータス: 提案（2026-12-13 改訂: PoC の AI 検証を Claude Code に限定）
- 日付: 2026-12-13

## 背景
- AI からの Redmine API 連携が PoC の前提。PoC の検証は Claude Code で行い、Amazon Quick は職場で検証する
- PoC 環境はインターネットに公開しない（[ADR-0005](0005-private-access-via-ssm-port-forwarding.md)）。職場もイントラ＋Site-to-Site VPN の非公開構成を想定
- Amazon Quick の MCP 連携はリモート MCP サーバー（Streamable HTTP 推奨）のみ、認証は OAuth（3LO/2LO）または認証なし。VPC 内プライベートエンドポイントへの直接接続はサポート外と記載されたドキュメントがある
- 既存 OSS の Redmine MCP サーバーは標準 REST API が中心で、カスタムプラグインの API や書込ガードレールは持たない

## 決定
- フェーズ 1 は既存 OSS の MCP サーバーを Claude Code から使い、効果を早く確認する
- その後 TypeScript + 公式 MCP SDK（Streamable HTTP）で `pm-mcp` を自作し、既存 EC2 上のコンテナとして動かす（Caddy の `/mcp` パス）
- 認証は利用者本人の Redmine API キー（ヘッダー）。操作者が本人として記録される
- 書込ツールは dry-run 既定・件数上限・削除なし・承認操作なし
- Quick 連携は職場で段階的に追加する。OAuth（RFC 9728）を後から足せる構造にしておき、到達経路は AgentCore Gateway 等のマネージドなゲートウェイ経由を第一候補とする

## 代替案
| 案 | 判断 |
|---|---|
| PoC で `/mcp` を公開し Quick まで検証 | 公開の手間・リスクに見合わない（ドメインもない）。職場では経路自体が別設計になるため PoC での検証価値が低い |
| 既存 OSS MCP サーバーのみで済ませる | カスタム機能・ガードレールを扱えないため、フェーズ 2 以降は自作 |
| Lambda + API Gateway で MCP をホスト | 常時稼働でない EC2 があるため PoC では利点が小さい。職場の Quick 経路（Q-A）では候補 |

## 結果
- PoC の追加費用はほぼなし
- 職場では Claude Code（イントラ）から即利用でき、Quick は経路の設計・承認後に追加できる
