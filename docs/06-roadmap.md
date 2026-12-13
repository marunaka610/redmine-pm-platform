# 06. ロードマップ

AI 連携が提案の本題のため、**AI から操作できる状態を最優先** で作り、画面系のカスタム機能は後段に回す。
（職場プレゼン向けのマイルストーン M1〜M5 は [08](08-poc-and-adoption.md#6-マイルストーン休日ベースの目安) を参照）

| フェーズ | 内容 | 成果物 / 完了条件 | 対応 M |
|---|---|---|---|
| 0. 構想 | 本ドキュメント群の作成・合意 | docs/ のレビュー完了、未決事項の解消 | - |
| 1. 基盤＋最小 AI 連携 | CDK（Network/Data/Compute/Ops）、Redmine イメージ、Caddy、起動/停止スクリプト（SSM ポートフォワード）、バックアップ、docker compose、CI、標準設定シード（[05](05-redmine-config.md)）、デモデータ生成、REST API 有効化、既存 OSS MCP で Claude Code 接続 | `up.sh` で起動し localhost:8080 で Redmine が使え、Claude Code から架空プロジェクトのチケットを検索・更新できる | M1 |
| 2. AI 連携本格化 | `pm-mcp`（Streamable HTTP, API キー認証, ガードレール, 操作ログ）、週報下書き・データ品質点検・進捗問い合わせ、Claude Code スキル、効果測定の開始 | Claude Code から U1・U3・U4 を実演でき、所要時間を計測済み | M2 |
| 3. 入力効率化 | 既存プラグイン選定・同梱、`pm_core`, `pm_grid`, `pm_wbs`, xlsx 入出力、AI による WBS 生成（F23） | 要件から AI が作った WBS をグリッド/ツリーで確認・修正して登録できる | M3 |
| 4. 帳票・品質 | `pm_documents`（計画書・完了報告書）, `pm_quality`（不具合曲線・テスト消化）, AI 所見下書き（F24） | 計画書の品質目標を計画線とした不具合曲線と、実績自動転記の完了報告書 | M4 |
| 5. 見える化・提案 | `pm_dashboard`（EVM・要員負荷・ポートフォリオ）、計測結果の集計、コスト実績、プレゼン資料作成 | プレゼン実施 | M5 |

## 未決事項

| # | 論点 | 選択肢 | 現時点の推奨 |
|---|---|---|---|
| Q1 | 利用人数・同時接続数 | PoC は本人＋AI のみ | t4g.small（職場規模は [08](08-poc-and-adoption.md#5-poc-構成と職場導入構成の差分) で別途試算） |
| Q2 | スポット中断（数分停止）を許容できるか | スポット / オンデマンド | スポット（業務影響が出たらオンデマンドに切替） |
| Q3 | 稼働方式 | **決定**: 使う時だけ起動 | `up.sh` / `down.sh` ＋ 深夜の自動停止 |
| Q4 | ドメイン・DNS | **決定**: なし | SSM ポートフォワードで localhost からアクセス |
| Q5 | 公開範囲 | **決定**: 公開しない | インバウンド全閉（[ADR-0005](adr/0005-private-access-via-ssm-port-forwarding.md)） |
| Q6 | Redmine バージョン | 6.x 最新 / 5.1 系 | 6.x 最新（必須プラグインが未対応なら再検討） |
| Q7 | メール通知 | SES / 外部 SMTP / なし | SES（サンドボックス解除申請が必要） |
| Q8 | 計画書・報告書様式 | 一般的な様式で作成 / 社内様式を参考 | PoC は一般的な様式（社外秘回避）。職場でテンプレート YAML を差し替え |
| Q9 | 商用プラグイン（Lychee 等）の検討可否 | 可 / 不可 | 不可（OSS + 自作）で開始 |
| Q10 | CI/CD | GitHub Actions / ローカルから cdk deploy | GitHub Actions（OIDC） |
| Q11 | Amazon Quick の検証 | **決定**: PoC は Claude Code のみ | Quick は職場で検証。接続パターンは [07](07-ai-integration.md#21-amazon-quick職場で検証poc-では設計のみ) |
| Q12 | Claude Code の接続方式 | pm-mcp へリモート接続 / 既存 OSS MCP を stdio | フェーズ 1 は既存 OSS、フェーズ 2 以降は pm-mcp に統一 |
| Q14 | 職場で Quick から MCP に届く経路 | AgentCore Gateway 等 / MCP のみ公開 / Claude Code に限定 | まず Claude Code 限定で開始し、Quick は AgentCore Gateway 案を第一候補に職場で検証 |
| Q15 | 職場構成の事前確認として Site-to-Site VPN を数時間だけ試すか | 試す / 試さない | 自宅ルーターが IPsec 対応なら任意で実施（時間課金のため数十円〜） |
| Q13 | 職場で求められる AI 利用ルール | 情報セキュリティ部門の規程次第 | プレゼン前に「AI 用ユーザー・権限・ログ・データ取扱い」の説明資料を用意 |
