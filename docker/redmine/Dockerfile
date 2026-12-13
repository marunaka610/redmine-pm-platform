# Redmine 本体は公式イメージをそのまま使う（カスタマイズ最小限: ADR-0006）。
# 追加するのは標準設定のシードスクリプトだけ。
ARG REDMINE_VERSION=6.1
FROM redmine:${REDMINE_VERSION}

# シード（トラッカー・ステータス・カスタムフィールド・ロール等）。rails runner で実行する
COPY --chown=redmine:redmine seed/ /usr/src/redmine/pm_seed/

# 本番相当の Puma 設定（t4g.small のメモリに合わせて 1 プロセス・最大 5 スレッド）
ENV RAILS_MAX_THREADS=5 \
    WEB_CONCURRENCY=0
