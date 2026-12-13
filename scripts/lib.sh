#!/usr/bin/env bash
# shellcheck disable=SC2034  # 呼び出し側で使う変数
# 共通処理: CloudFormation 出力の取得など。各スクリプトから source する。
set -euo pipefail

export AWS_REGION="${PM_REGION:-${AWS_REGION:-ap-northeast-1}}"
export AWS_PAGER=""
SSM_PREFIX="${PM_SSM_PREFIX:-/redmine-pm}"
COMPUTE_STACK="${PM_COMPUTE_STACK:-RedminePmCompute}"
LOCAL_PORT="${PM_LOCAL_PORT:-8080}"

log() { printf '[%s] %s\n' "$(date +%H:%M:%S)" "$*" >&2; }
die() { log "ERROR: $*"; exit 1; }

require() {
  for c in "$@"; do command -v "$c" >/dev/null || die "$c が見つかりません"; done
}

stack_output() {
  aws cloudformation describe-stacks --stack-name "$COMPUTE_STACK" \
    --query "Stacks[0].Outputs[?OutputKey=='$1'].OutputValue" --output text
}

load_outputs() {
  CLUSTER=$(stack_output ClusterName)
  SERVICE=$(stack_output ServiceName)
  ASG=$(stack_output AsgName)
  BUCKET=$(stack_output BackupBucketName)
  [ -n "$CLUSTER" ] && [ "$CLUSTER" != "None" ] || die "$COMPUTE_STACK の出力が取得できません（未デプロイ？）"
}

# 稼働中のコンテナインスタンスの EC2 ID（無ければ空）
instance_id() {
  local arns
  arns=$(aws ecs list-container-instances --cluster "$CLUSTER" --status ACTIVE \
    --query 'containerInstanceArns' --output text)
  [ -z "$arns" ] || [ "$arns" = "None" ] && return 0
  # shellcheck disable=SC2086
  aws ecs describe-container-instances --cluster "$CLUSTER" --container-instances $arns \
    --query 'containerInstances[0].ec2InstanceId' --output text
}

running_count() {
  aws ecs describe-services --cluster "$CLUSTER" --services "$SERVICE" \
    --query 'services[0].runningCount' --output text
}

# SSM Run Command でホスト上のシェルを実行し、完了まで待って出力を表示する
run_on_host() {
  local iid="$1" script="$2" timeout="${3:-1800}" cmd_id status params
  params=$(python3 -c 'import json,sys; print(json.dumps({"commands": [sys.argv[1]], "executionTimeout": [sys.argv[2]]}))' "$script" "$timeout")
  cmd_id=$(aws ssm send-command --instance-ids "$iid" --document-name AWS-RunShellScript \
    --parameters "$params" --timeout-seconds 600 --query 'Command.CommandId' --output text)
  log "Run Command: $cmd_id"
  while :; do
    status=$(aws ssm get-command-invocation --command-id "$cmd_id" --instance-id "$iid" \
      --query Status --output text 2>/dev/null || echo Pending)
    case "$status" in
      Pending|InProgress|Delayed) sleep 5 ;;
      *) break ;;
    esac
  done
  aws ssm get-command-invocation --command-id "$cmd_id" --instance-id "$iid" \
    --query '[StandardOutputContent,StandardErrorContent]' --output text >&2
  [ "$status" = "Success" ] || die "Run Command が $status で終了しました"
}

# ホスト上で指定 ECS コンテナの ID を取るシェル断片
container_sel() {
  printf '$(docker ps -q --filter label=com.amazonaws.ecs.container-name=%s | head -1)' "$1"
}
