# ADR-0004: 自作 MCP サーバーを同一 EC2 で動かし、Quick 向けは Cognito の OAuth で保護する

- ステータス: 提案
- 日付: 2026-12-13

## 背景
- AI（Amazon Quick / Claude Code）からの Redmine API 連携が PoC の前提
- Amazon Quick の MCP 連携はリモート MCP サーバー（Streamable HTTP 推奨）のみで、認証は OAuth（3LO/2LO）または認証なし
- 既存 OSS の Redmine MCP サーバーは標準 REST API が中心で、カスタムプラグインの API や書込ガードレールは持たない

## 決定
- フェーズ 1 は既存 OSS の MCP サーバーを Claude Code から使い、効果を早く確認する
- その後 TypeScript + 公式 MCP SDK で `pm-mcp` を自作し、既存 EC2 上のコンテナとして動かす（Caddy の `/mcp` パスで公開）
- Quick 向けは Amazon Cognito（M2M クライアント, client credentials）が発行したトークンを `pm-mcp` で検証する
- Claude Code 向けは各ユーザーの Redmine API キーで認証する（操作者を本人として記録）
- 書込ツールは dry-run 既定・件数上限・削除なし・承認操作なし

## 代替案
| 案 | 不採用理由 |
|---|---|
| 認証なしで公開 | 公開エンドポイントのため不可 |
| MCP サーバー内で独自に OAuth を実装 | セキュリティ上の作り込みが増え、職場での説明が難しい |
| Amazon Bedrock AgentCore Gateway 経由 | 職場導入時の有力候補だが、PoC では費用・構成が増える。職場構成案として記載に留める |
| Lambda + API Gateway で MCP をホスト | 常時稼働の EC2 があるため追加の利点が小さい |

## 結果
- 追加費用はほぼ Cognito の M2M トークン発行分のみ（少額・要確認）
- `/mcp` はインターネット公開が必要になるため、Redmine 本体への IP 制限と両立する経路設計（パス単位の制限）が必要
