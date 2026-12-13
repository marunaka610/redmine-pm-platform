# mcp

自作 MCP サーバー `pm-mcp`（TypeScript + 公式 MCP SDK, Streamable HTTP）。Amazon Quick / Claude Code から Redmine 標準 REST API を利用し、PM 固有のロジック（WBS 採番・不具合曲線・EVM・帳票下書き・データ点検・書込ガードレール）を担う（フェーズ 2 で実装）。設計は [docs/07-ai-integration.md](../docs/07-ai-integration.md) を参照。
