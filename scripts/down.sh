#!/usr/bin/env bash
# shellcheck source=scripts/lib.sh
# バックアップ（pg_dump + 添付ファイル → S3）してから停止する。
# PM_SKIP_BACKUP=1 でバックアップを省略。
source "$(dirname "$0")/lib.sh"
require aws
load_outputs

IID=$(instance_id)
if [ -n "$IID" ] && [ "$(running_count)" = "1" ] && [ "${PM_SKIP_BACKUP:-0}" != "1" ]; then
  log "バックアップ → s3://$BUCKET/"
  run_on_host "$IID" "set -euo pipefail
TS=\$(date +%Y%m%d-%H%M%S)
PG=$(container_sel postgres)
docker exec \$PG pg_dump -U redmine -Fc redmine > /data/backup/redmine-\$TS.dump
tar -C /data -czf /data/backup/files-\$TS.tar.gz redmine-files
aws s3 cp /data/backup/redmine-\$TS.dump s3://$BUCKET/db/ --region $AWS_REGION
aws s3 cp /data/backup/files-\$TS.tar.gz s3://$BUCKET/files/ --region $AWS_REGION
find /data/backup -type f -mtime +3 -delete
ls -lh /data/backup"
fi

log "ECS サービスを 0 に"
aws ecs update-service --cluster "$CLUSTER" --service "$SERVICE" --desired-count 0 >/dev/null
for _ in $(seq 1 60); do
  [ "$(running_count)" = "0" ] && break
  sleep 5
done
log "ASG を 0 に"
aws autoscaling set-desired-capacity --auto-scaling-group-name "$ASG" --desired-capacity 0
log "停止しました（EBS とスナップショット、S3 は残ります）"
