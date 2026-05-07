#!/bin/bash
set -e
PROJECT_DIR="$(pwd)"
INPUT=$(cat)

# 安全地提取命令字符串（支持顶层和嵌套 input.command 格式）
CMD=""
if [ -n "$INPUT" ]; then
  CMD=$(echo "$INPUT" | python3 -c "
import json,sys
try:
    d=json.load(sys.stdin)
    # 尝试多个可能的字段名和嵌套路径
    cmd = d.get('command',
        d.get('cmd',
        d.get('input',{}).get('command','')))
    if cmd:
        print(cmd)
except: pass
" 2>/dev/null || echo "")
fi

# 如果没有提取到命令，尝试原始文本匹配（降级策略）
if [ -z "$CMD" ] && [ -n "$INPUT" ]; then
  CMD=$(echo "$INPUT" | grep -oE '"command"\s*:\s*"[^"]*"' | head -1 | sed 's/.*:"//;s/"$//' || echo "")
fi

# 1. 危险拦截
DANGER_PATTERNS="rm +-rf|git +push +--force|git +reset +--hard|sudo |curl .*\| *sh|curl .*\| *bash"
if [ -n "$CMD" ] && echo "$CMD" | grep -qiE "$DANGER_PATTERNS" 2>/dev/null; then
  MATCH=$(echo "$CMD" | grep -oiE "$DANGER_PATTERNS" | head -1 || echo "unknown")
  echo ""
  echo "🚫 HARNESS BLOCKED: 危险命令被拦截"
  echo "   匹配: $MATCH"
  echo "   原始: ${CMD:0:200}"
  echo ""
  exit 1
fi

# 2. Tool Input Repair Layer
if [ -f "$PROJECT_DIR/.claude/lib/tool-repair.sh" ] && [ -n "$INPUT" ]; then
  # 提取工具名
  TOOL_NAME=$(echo "$INPUT" | python3 -c "
import json,sys
try:
    d=json.load(sys.stdin)
    print(d.get('tool_name', d.get('tool', 'unknown')))
except: print('unknown')
" 2>/dev/null || echo "unknown")

  REPAIR_RESULT=$(echo "$INPUT" | bash "$PROJECT_DIR/.claude/lib/tool-repair.sh" "$TOOL_NAME" 2>/dev/null || echo "")
  if echo "$REPAIR_RESULT" | grep -q '"status":"repaired"' 2>/dev/null; then
    REPAIRS=$(echo "$REPAIR_RESULT" | python3 -c "
import json,sys
try:
    d=json.load(sys.stdin)
    print(', '.join(d.get('repairs',[])))
except: pass
" 2>/dev/null || echo "")
    echo ""
    echo "🔧 Tool Input Repaired: $REPAIRS"
    echo "   注意: 修复结果显示在此，原始输入未被修改（Claude Code 平台限制）"
    echo "   如果工具调用失败，请参考上述修复信息重新构造输入"
    echo ""
  fi
fi

# 3. 幂等检查
if [ -f "$PROJECT_DIR/.claude/state.md" ] && [ -f "$PROJECT_DIR/.claude/lib/idempotency.sh" ]; then
  CURRENT_TASK=$(grep "^- task" "$PROJECT_DIR/.claude/state.md" 2>/dev/null | grep -v "x]" | head -1 | sed 's/.*task-/task-/' | awk '{print $1}' || echo "")
  if [ -n "$CURRENT_TASK" ]; then
    bash "$PROJECT_DIR/.claude/lib/idempotency.sh" "$PROJECT_DIR" check "$CURRENT_TASK" 2>/dev/null || true
  fi
fi

exit 0
