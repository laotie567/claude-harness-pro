#!/bin/bash
# PostToolUse Hook — 薄壳，委托给 lib/ 版本
set -e
PROJECT_DIR="$(pwd)"
LIB="$PROJECT_DIR/.claude/lib/post-tool-use.sh"
if [ -f "$LIB" ]; then
  exec bash "$LIB"
else
  echo "⚠️ lib/post-tool-use.sh not found at $LIB"
  exit 0
fi
