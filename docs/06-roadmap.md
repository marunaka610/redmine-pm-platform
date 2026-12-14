# 06. ロードマップ

AI 連携が提案の本題のため、**AI から操作できる状態を最優先** で作る。Redmine は標準機能＋設定のみで使い、UI プラグインはパイロット後に判断する（[ADR-0006](adr/0006-minimal-customization-logic-outside-redmine.md)）。
（職場プレゼン向けのマイルストーン M1〜M5 は [08](08-poc-and-adoption.md#6-マイルストーン休日ベースの目安) を参照）

| フェーズ | 内容 | 成果物 / 完了条件 | 対応 M |
|---|---|---|---|
| 0. 構想 | 本ドキュメント群の作成・合意 | docs/ のレビュー完了、未決事項の解消 | - |
| 1. 基盤＋最小 AI 連携 | CDK（Network/Data/Compute/Ops）、Redmine イメージ、Caddy、起動/停止スクリプト（SSM ポートフォワード）、バックアップ、docker compose、CI、標準設定シード（[05](05-redmine-config.md)）、デモデータ生成、REST API 有効化、既存 OSS MCP で Claude Code 接続 | `up.sh` で起動し localhost:8080 で Redmine が使え、Claude Code から架空プロジェクトのチケットを検索・更新できる | M1 |
| 2. AI 連携本格化 | `pm-mcp`（Streamable HTTP, API キー認証, ガードレール, 操作ログ）、週報下書き・データ品質点検・進捗問い合わせ、Claude Code スキル、効果測定の開始 | Claude Code から U1・U3・U4 を実演でき、所要時間を計測済み | M2 |
| 3. 入力を AI 経由に | `import_table`・`apply_wbs`（WBS 番号採番）、AI 経由の状態更新（F26）、議事録→チケット、必要最小限の既存プラグイン | Excel の表や要件から AI が WBS を作って一括登録し、作業内容からチケット更新できる。入力の手間を計測 | M3 |
| 4. 帳票・品質 | Wiki テンプレート（計画書・完了報告書）、`pm-mcp` の `quality`・`evm`・`docs`、グラフ画像の添付 | 計画値（CF）を計画線とした不具合曲線と、実績を差し込んだ完了報告書の下書きを AI が作れる | M4 |
| 5. 提案 | 計測結果の集計、コスト実績、スクリーンショット、プレゼン資料の仕上げ | プレゼン実施 | M5 |
| （パイロット後） | UI プラグイン（[04 付録](04-custom-plugins.md#付録-ui-プラグイン設計案パイロット後に判断)）を要望に応じて | 標準 UI＋AI で不便な点が具体化していること | - |

## 未決事項

| # | 論点 | 選択肢 | 現時点の推奨 |
|---|---|---|---|
| Q1 | 利用人数・同時接続数 | PoC は本人＋AI のみ | t4g.small（職場規模は [08](08-poc-and-adoption.md#5-poc-構成と職場導入構成の差分) で別途試算） |
| Q2 | スポット中断（数分停止）を許容できるか | スポット / オンデマンド | スポット（業務影響が出たらオンデマンドに切替） |
| Q3 | 稼働方式 | **決定**: 使う時だけ起動 | `up.sh` / `down.sh` ＋ 深夜の自動停止 |
| Q4 | ドメイン・DNS | **決定**: なし | SSM ポートフォワードで localhost からアクセス |
| Q5 | 公開範囲 | **決定**: 公開しない | インバウンド全閉（[ADR-0005](adr/0005-private-access-via-ssm-port-forwarding.md)） |
| Q6 | Redmine バージョン | 6.x 最新 / 5.1 系 | 6.x 最新（標準機能のみ依存のため制約は小さい） |
| Q7 | メール通知 | SES / 外部 SMTP / なし | SES（サンドボックス解除申請が必要） |
| Q8 | 計画書・報告書様式 | 一般的な様式で作成 / 社内様式を参考 | PoC は一般的な様式（社外秘回避）。職場でテンプレート YAML を差し替え |
| Q9 | 商用プラグイン（Lychee 等）の検討可否 | 可 / 不可 | 不可。プラグイン自体を最小限にする |
| Q10 | CI/CD | GitHub Actions / ローカルから cdk deploy | GitHub Actions（OIDC） |
| Q11 | Amazon Quick の検証 | **決定**: PoC は Claude Code のみ | Quick は職場で検証。接続パターンは [07](07-ai-integration.md#21-amazon-quick職場で検証poc-では設計のみ) |
| Q12 | Claude Code の接続方式 | pm-mcp へリモート接続 / 既存 OSS MCP を stdio | フェーズ 1 は既存 OSS、フェーズ 2 以降は pm-mcp に統一 |
| Q14 | 職場で Quick から MCP に届く経路 | AgentCore Gateway 等 / MCP のみ公開 / Claude Code に限定 | まず Claude Code 限定で開始し、Quick は AgentCore Gateway 案を第一候補に職場で検証 |
| Q15 | 職場構成の事前確認として Site-to-Site VPN を数時間だけ試すか | 試す / 試さない | 自宅ルーターが IPsec 対応なら任意で実施（時間課金のため数十円〜） |
| Q16 | 職場のネットワーク接続方式 | N0 既存経路 / N1 Site-to-Site VPN 新設（イントラ接続）/ N2 公開＋ゼロトラスト（Entra ID・HTTPS・WAF） | 既存経路があれば N0（+$0）。無ければ費用は N2（約 +1,800 円/月）が N1（約 +5,300 円/月）より安く Quick 連携もしやすいが、公開の社内合意が前提。パイロット中は SSM ポートフォワードで開始可。比較は [09 §3.3](09-cost-estimate.md#33-ネットワーク接続方式未決-06-q16) |
| Q13 | 職場で求められる AI 利用ルール | 情報セキュリティ部門の規程次第 | プレゼン前に「AI 用ユーザー・権限・ログ・データ取扱い」の説明資料を用意 |
