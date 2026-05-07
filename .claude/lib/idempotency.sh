#!/bin/bash
# 幂等性引擎
# 用法: bash idempotency.sh [项目目录] <check|mark> [task_id]

PROJECT_DIR="${1:-$(pwd)}"
ACTION="${2:-check}"
TASK_ID="${3:-}"
MARKER_DIR="$PROJECT_DIR/.claude/evidence/idempotency"

mkdir -p "$MARKER_DIR"

# 跨平台 md5 计算
compute_hash() {
  if command -v md5sum >/dev/null 2>&1; then
    md5sum | awk '{print $1}'
  elif command -v md5 >/dev/null 2>&1; then
    md5 | awk '{print $NF}'
  else
    # 降级：用 git diff 的字符串本身
    cat
  fi
}

case "$ACTION" in
  check)
    [ -z "$TASK_ID" ] && exit 1
    MARKER="$MARKER_DIR/${TASK_ID}.done"
    if [ -f "$MARKER" ]; then
      HASH=$(head -1 "$MARKER" 2>/dev/null)
      CURRENT=$(git diff --shortstat 2>/dev/null | compute_hash || echo "nogit")
      if [ "$HASH" = "$CURRENT" ]; then
        echo "IDEMPOTENT: $TASK_ID 已执行且输入未变。跳过。"
        exit 0
      else
        echo "DIRTY: $TASK_ID 输入已变，需重新执行。"
        exit 1
      fi
    else
      echo "NEW: $TASK_ID 未执行。"
      exit 1
    fi
    ;;
  mark)
    [ -z "$TASK_ID" ] && exit 1
    MARKER="$MARKER_DIR/${TASK_ID}.done"
    HASH=$(git diff --shortstat 2>/dev/null | compute_hash || echo "nogit")
    echo "$HASH" > "$MARKER"
    echo "✅ 标记 $TASK_ID 完成"
    ;;
  *)
    echo "Usage: bash idempotency.sh [dir] <check|mark> [task_id]"
    exit 1
    ;;
esac
