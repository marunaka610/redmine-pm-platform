#!/usr/bin/env bash
# shellcheck source=scripts/lib.sh
# 起動して localhost:${PM_LOCAL_PORT:-8080} へポートフォワードする。
# 起動済みなら tunnel だけ張り直す。Ctrl+C で tunnel を閉じる（インスタンスは止まらない。停止は down.sh）。
source "$(dirname "$0")/lib.sh"
require aws session-manager-plugin
load_outputs

if [ "$(running_count)" != "1" ]; then
  log "ASG を 1 台に"
  aws autoscaling set-desired-capacity --auto-scaling-group-name "$ASG" --desired-capacity 1
  log "ECS サービスを 1 タスクに"
  aws ecs update-service --cluster "$CLUSTER" --service "$SERVICE" --desired-count 1 >/dev/null
  log "タスク起動待ち（初回はイメージ取得で 5〜10 分）"
  for _ in $(seq 1 120); do
    [ "$(running_count)" = "1" ] && break
    sleep 10
  done
  [ "$(running_count)" = "1" ] || die "タスクが起動しません。ECS コンソールのイベントとログを確認してください"
fi

IID=$(instance_id)
[ -n "$IID" ] || die "コンテナインスタンスが見つかりません"
log "Redmine の応答待ち"
run_on_host "$IID" 'for i in $(seq 1 60); do curl -sf -o /dev/null http://127.0.0.1:8080/login && echo ready && exit 0; sleep 5; done; exit 1' 600

log "ポートフォワード開始: http://localhost:$LOCAL_PORT （Ctrl+C で終了）"
exec aws ssm start-session --target "$IID" --document-name AWS-StartPortForwardingSession \
  --parameters "{\"portNumber\":[\"8080\"],\"localPortNumber\":[\"$LOCAL_PORT\"]}"
