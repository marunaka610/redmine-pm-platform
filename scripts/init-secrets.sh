#!/usr/bin/env bash
# shellcheck source=scripts/lib.sh
# SSM Parameter Store に SecureString を作る（存在すれば何もしない）。
# CloudFormation では SecureString を作れないため、cdk deploy の前に 1 回だけ実行する。
source "$(dirname "$0")/lib.sh"
require aws openssl

put_if_missing() {
  local name="$SSM_PREFIX/$1" value="$2"
  if aws ssm get-parameter --name "$name" >/dev/null 2>&1; then
    log "存在するのでスキップ: $name"
  else
    aws ssm put-parameter --name "$name" --type SecureString --value "$value" >/dev/null
    log "作成: $name"
  fi
}

put_if_missing db-password "$(openssl rand -hex 24)"
put_if_missing secret-key-base "$(openssl rand -hex 64)"
put_if_missing admin-password "$(openssl rand -base64 18 | tr -d '/+=')"
log "admin の初期パスワード: aws ssm get-parameter --name $SSM_PREFIX/admin-password --with-decryption --query Parameter.Value --output text"
