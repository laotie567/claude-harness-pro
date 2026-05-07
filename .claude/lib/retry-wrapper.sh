#!/bin/bash
# 重试包装器 — 指数退避
# 用法: bash retry-wrapper.sh "命令" [最大重试次数] [退避基数]

CMD="$1"
MAX_RETRIES="${2:-3}"
BACKOFF="${3:-2}"

if [ -z "$CMD" ]; then
  echo "Usage: bash retry-wrapper.sh 'command' [max_retries] [backoff]"
  exit 1
fi

ATTEMPT=1
while [ $ATTEMPT -le $MAX_RETRIES ]; do
  # 先执行命令，单独捕获退出码
  bash -c "$CMD" 2>&1
  EXIT_CODE=$?

  if [ $EXIT_CODE -eq 0 ]; then
    exit 0
  fi

  if [ $ATTEMPT -eq $MAX_RETRIES ]; then
    echo ""
    echo "❌ 重试耗尽 ($MAX_RETRIES/$MAX_RETRIES): $CMD"
    echo "   退出码: $EXIT_CODE"
    echo ""
    exit $EXIT_CODE
  fi

  WAIT=$((BACKOFF ** ATTEMPT))
  echo ""
  echo "⚠️ 第 $ATTEMPT 次失败（退出码 $EXIT_CODE），${WAIT}s 后重试..."
  sleep $WAIT
  ATTEMPT=$((ATTEMPT + 1))
done
