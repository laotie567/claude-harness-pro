#!/bin/bash
# 上下文监控 — 基于轮次计数文件估算上下文使用率
# 用法: bash context-monitor.sh [项目目录]

PROJECT_DIR="${1:-$(pwd)}"
STATE="$PROJECT_DIR/.claude/state.md"
ROUND_FILE="$PROJECT_DIR/.claude/evidence/.round-count"

# 从 project.json 读取阈值，默认 0.7（70%）
THRESHOLD=70
if [ -f "$PROJECT_DIR/project.json" ]; then
  VAL=$(python3 -c "
import json
try:
    d=json.load(open('$PROJECT_DIR/project.json'))
    t=d.get('constraints',{}).get('context_reset_threshold',0.7)
    print(int(t*100))
except: print(70)
" 2>/dev/null || echo "70")
  [ -n "$VAL" ] && THRESHOLD="$VAL"
fi

# 读取轮次计数（由 session-start.sh 递增）
ROUNDS=0
if [ -f "$ROUND_FILE" ]; then
  ROUNDS=$(cat "$ROUND_FILE" 2>/dev/null || echo "0")
fi

# 估算使用率：每轮约消耗 ~4% 上下文（基于 200K 窗口，~50 轮对话触发上限）
# 简化公式：RATIO = min(95, ROUNDS * 4 + 10)
RATIO=$((ROUNDS * 4 + 10))
[ "$RATIO" -gt 95 ] && RATIO=95

if [ "$RATIO" -gt "$THRESHOLD" ]; then
  echo ""
  echo "⚠️  上下文使用率较高 (~${RATIO}%, ~${ROUNDS} 轮)"
  echo "   建议执行 /compact 或结束当前会话"
fi
