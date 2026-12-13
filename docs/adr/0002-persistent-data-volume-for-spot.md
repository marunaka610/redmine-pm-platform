# ADR-0002: スポットインスタンスと AZ 固定の永続データ EBS

- ステータス: 提案
- 日付: 2026-12-13

## 背景
スポットはオンデマンドより大幅に安いが、中断時にインスタンスが入れ替わる。DB をコンテナで持つため、データを失わない仕組みが必要。

## 決定
- データ専用 EBS（gp3 10GB）を CDK の DataStack で作成（RETAIN）。ASG は同一 AZ に固定
- UserData で起動時に attach-volume / mount / Elastic IP の associate を行う
- `ECS_ENABLE_SPOT_INSTANCE_DRAINING=true` で中断通知時にタスクを停止（PostgreSQL を正常終了させる）
- オンデマンドへの切替は設定値 `useSpot` で行える

## 結果
- インスタンス入替後も同じデータ・同じ IP で復帰する
- AZ 障害時は自動復旧しない（スナップショットから別 AZ に復元する手順で対応）
