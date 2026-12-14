# ADR-0001: ALB・NAT Gateway・RDS を使わない単一 EC2 構成

- ステータス: 提案
- 日付: 2026-12-13

## 背景
要件は「ECS on EC2 で Redmine を構築し、料金は最低価格を目指す」。ALB・NAT Gateway・RDS はそれぞれ月 $18〜45 の固定費があり、小規模利用では EC2 本体より高くつく。

## 決定
- Public Subnet に EC2（t4g.small, スポット優先）を 1 台置き、ECS タスク（host ネットワーク）で caddy / redmine / postgres を動かす
- 入口は Caddy（パス振り分けのみ。アクセス方式は [ADR-0005](0005-private-access-via-ssm-port-forwarding.md)）、DB は PostgreSQL コンテナ + 永続データ EBS
- バックアップは pg_dump → S3（日次）と EBS スナップショット（週次）

## 結果
- 常時稼働でも月額 約 $14〜24、使う時だけ起動なら約 $3 に抑えられる
- 可用性は単一 AZ・単一インスタンス。デプロイ時・スポット中断時に数十秒〜数分の停止が発生する
- 利用規模が拡大したら RDS・ALB・複数台構成へ段階的に移行可能（CDK のスタック分割で差し替え範囲を局所化）
