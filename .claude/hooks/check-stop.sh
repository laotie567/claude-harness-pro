#!/bin/bash
set -e
PROJECT_DIR="$(pwd)"

echo ""
echo "🛑 保存状态..."

# 持久化进度
if [ -f "$PROJECT_DIR/.claude/state.md" ]; then
  NOW=$(date '+%Y-%m-%d %H:%M:%S')
  if grep -q "^- session_end:" "$PROJECT_DIR/.claude/state.md" 2>/dev/null; then
    sed -i.bak "s/^- session_end:.*/- session_end: $NOW/" "$PROJECT_DIR/.claude/state.md" 2>/dev/null || true
  else
    sed -i.bak "/^## Current/i\\
- session_end: $NOW" "$PROJECT_DIR/.claude/state.md" 2>/dev/null || true
  fi
  rm -f "$PROJECT_DIR/.claude/state.md.bak"
fi

# 未提交提醒
if [ -n "$(git status --short 2>/dev/null)" ]; then
  echo "⚠️ 有未提交更改"
  git status --short
fi

echo "✅ 状态已保存"
echo ""
exit 0
