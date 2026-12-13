#!/usr/bin/env bash
# shellcheck source=scripts/lib.sh
# AWS 上の Redmine に標準設定（seed/setup.rb）と架空デモデータ（seed/demo.rb）を投入する。
#   scripts/seed.sh           # setup のみ
#   scripts/seed.sh demo      # setup + デモ
#   scripts/seed.sh demo-reset# setup + デモを作り直す
# ローカル（docker compose）では docs/runbook.md の手順を使う。
source "$(dirname "$0")/lib.sh"
require aws
load_outputs
IID=$(instance_id)
[ -n "$IID" ] || die "起動していません。先に scripts/up.sh"

RM=$(container_sel redmine)
RUN="docker exec -u redmine -e REDMINE_ADMIN_PASSWORD -e DEMO_RESET $RM bin/rails runner -e production"

SCRIPT="set -euo pipefail
# admin パスワードはホスト上で SSM から取得（Run Command の履歴に値を残さない）
export REDMINE_ADMIN_PASSWORD=\$(aws ssm get-parameter --region $AWS_REGION --name $SSM_PREFIX/admin-password --with-decryption --query Parameter.Value --output text 2>/dev/null || true)
export DEMO_RESET='$([ "${1:-}" = demo-reset ] && echo 1 || echo '')'
$RUN pm_seed/setup.rb"
case "${1:-}" in
  demo|demo-reset) SCRIPT+="
$RUN pm_seed/demo.rb | grep -v -i 'api.\\?key'" ;;
  "") ;;
  *) die "引数は demo / demo-reset のみ" ;;
esac
run_on_host "$IID" "$SCRIPT"
log "完了。API キーは Redmine の 個人設定 → APIアクセスキー から取得してください"
