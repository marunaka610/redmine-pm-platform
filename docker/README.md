# docker

| パス | 内容 |
|---|---|
| `redmine/Dockerfile` | 公式 `redmine:6.1` に `seed/` を同梱しただけ（プラグインなし。ADR-0006） |
| `caddy/` | `:8080` で `/` → Redmine、`/mcp` → pm-mcp（フェーズ 2）へ振り分け |
| `compose.yaml` | ローカル開発用（postgres + redmine + caddy、`127.0.0.1:8080`） |

ビルドコンテキストはリポジトリ直下（`.dockerignore` で `docker/redmine/` と `seed/` だけを通す）。手順は [docs/runbook.md](../docs/runbook.md)。
