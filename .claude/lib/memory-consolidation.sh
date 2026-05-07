#!/bin/bash
# 记忆整合 — 压缩evidence目录
# 用法: bash memory-consolidation.sh [项目目录]

PROJECT_DIR="${1:-$(pwd)}"
EVIDENCE="$PROJECT_DIR/.claude/evidence"

if [ ! -d "$EVIDENCE" ]; then
  echo "No evidence directory"
  exit 0
fi

COUNT=$(find "$EVIDENCE" -type f 2>/dev/null | wc -l | tr -d ' ')
if [ "$COUNT" -lt 50 ]; then
  echo "Evidence count: $COUNT (< 50), no consolidation needed"
  exit 0
fi

echo ""
echo "🧠 Memory Consolidation"
echo "  Evidence files: $COUNT"

# 保留最近7天的文件，压缩更早的
find "$EVIDENCE" -name "*.md" -mtime +7 -type f | while read f; do
  # 提取关键信息（前10行）追加到 consolidated.md
  head -10 "$f" >> "$EVIDENCE/consolidated.md" 2>/dev/null
  echo "---" >> "$EVIDENCE/consolidated.md"
  rm "$f"
done

echo "  ✅ Consolidated"

# 清理空目录
find "$EVIDENCE" -type d -empty -delete 2>/dev/null || true
