#!/bin/bash
set -e
PROJECT_DIR="$(pwd)"
STATE="$PROJECT_DIR/.claude/state.md"

echo ""
echo "═══ Harness Pro ═══"

# 技术栈
if [ -f "project.json" ]; then
  python3 -c "
import json
try:
  d=json.load(open('project.json'))
  ts=d.get('tech_stack',{})
  print('  技术栈: ' + ', '.join(f'{k}={v}' for k,v in ts.items() if v))
except: pass
" 2>/dev/null
fi

# Git
echo "  分支: $(git branch --show-current 2>/dev/null || echo 'N/A')"
echo "  未提交: $(git status --short 2>/dev/null | wc -l | tr -d ' ') 个文件"
echo "  最近: $(git log --oneline -1 2>/dev/null || echo 'N/A')"

# 当前任务
if [ -f "$STATE" ]; then
  echo ""
  grep "^## Current" -A5 "$STATE" 2>/dev/null | head -6
fi

# 待办
if [ -f "Plans.md" ]; then
  PENDING=$(grep "^- \[ \]" Plans.md 2>/dev/null | wc -l | tr -d ' ')
  [ "$PENDING" -gt 0 ] && echo "  待办: $PENDING"
fi

# 轮次计数（供 context-monitor 使用）
ROUND_FILE="$PROJECT_DIR/.claude/evidence/.round-count"
mkdir -p "$(dirname "$ROUND_FILE")"
if [ -f "$ROUND_FILE" ]; then
  ROUNDS=$(($(cat "$ROUND_FILE" 2>/dev/null || echo "0") + 1))
else
  ROUNDS=1
fi
echo "$ROUNDS" > "$ROUND_FILE"

# 上下文监控（运行lib脚本）
if [ -f "$PROJECT_DIR/.claude/lib/context-monitor.sh" ]; then
  bash "$PROJECT_DIR/.claude/lib/context-monitor.sh" "$PROJECT_DIR" 2>/dev/null || true
fi

# 记忆整合检查
EVIDENCE_DIR="$PROJECT_DIR/.claude/evidence"
if [ -d "$EVIDENCE_DIR" ]; then
  COUNT=$(find "$EVIDENCE_DIR" -type f 2>/dev/null | wc -l | tr -d ' ')
  if [ "$COUNT" -gt 50 ]; then
    echo ""
    echo "💡 提示: evidence 目录有 $COUNT 个文件，建议运行记忆整合"
    echo "   bash .claude/lib/memory-consolidation.sh"
  fi
fi

echo ""
