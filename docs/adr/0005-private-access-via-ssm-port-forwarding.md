# ADR-0005: インバウンド全閉とし、SSM Session Manager のポートフォワードでアクセスする

- ステータス: 提案
- 日付: 2026-12-13

## 背景
- PoC は本人と AI（ローカル PC の Claude Code）だけが使う。ドメインはなく、インターネットに公開したくない
- 自宅回線はグローバル IP が変わるため、セキュリティグループの IP 制限は運用が厳しい
- 職場ではイントラから Site-to-Site VPN で AWS に接続する想定で、「非公開」の考え方を揃えたい
- 費用は最小にしたい

## 検討した選択肢
| 案 | 月額目安 | 長所 | 短所 |
|---|---|---|---|
| **SSM ポートフォワード** | $0 | インバウンド全閉・ドメイン/証明書不要・IAM で利用者を限定・AWS 標準機能 | ローカルに AWS CLI と Session Manager プラグインが必要。アイドルでトンネルが切れる |
| Tailscale 等のメッシュ VPN | $0（無料プラン） | 常時つながり使いやすい | 外部 SaaS 依存。職場構成との関連が薄い |
| Site-to-Site VPN | 約 $36 | 職場と同方式 | 常時は高い。自宅ルーターの IPsec 対応が必要 |
| Client VPN | 約 $75〜 | 標準的なリモートアクセス | 高い |
| ドメイン + 公開 HTTPS + IP 制限 | 約 $2〜 | ブラウザだけで使える | 公開の手間・リスク、IP 変動に追従が必要 |

## 決定
- セキュリティグループのインバウンドは全閉、アウトバウンドは 443 のみ
- `aws ssm start-session --document-name AWS-StartPortForwardingSession` で EC2 の 8080（Caddy）を自宅 PC の `localhost:8080` に転送
- Caddy が `/` を Redmine、`/mcp` を pm-mcp に振り分ける（トンネル 1 本）
- 起動・停止とトンネル作成を `scripts/up.sh` / `down.sh` にまとめる
- 職場構成の事前確認として、必要なら Site-to-Site VPN を数時間だけ張って検証する（任意）

## 結果
- 公開エンドポイントがなく、攻撃面が最小。ドメイン・証明書・Elastic IP が不要
- Redmine の「ホスト名」設定は `localhost:8080` になる（通知メール内のリンク等は PoC では割り切る）
- Amazon Quick からは到達できない（PoC では Quick を検証しない方針と整合）
