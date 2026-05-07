#!/bin/bash
# 工具修复遥测 — 记录修复率 per (model, tool)
# 帮助发现模型在特定契约上的回归
# 用法: bash telemetry.sh [项目目录] <log|report>

PROJECT_DIR="${1:-$(pwd)}"
ACTION="${2:-report}"
REPAIR_LOG="$PROJECT_DIR/.claude/evidence/tool-repairs.log"
TELEMETRY_FILE="$PROJECT_DIR/.claude/evidence/telemetry.json"

mkdir -p "$(dirname "$REPAIR_LOG")"

case "$ACTION" in
  log)
    EVENT="$3"
    if [ -n "$EVENT" ]; then
      echo "$(date '+%Y-%m-%d %H:%M:%S') $EVENT" >> "$REPAIR_LOG"
    fi
    ;;

  report)
    if [ ! -f "$REPAIR_LOG" ]; then
      echo "暂无修复记录"
      exit 0
    fi
    echo ""
    echo "📊 Tool Repair Telemetry"
    echo ""
    export _TEL_REPAIR_LOG="$REPAIR_LOG"
    python3 << 'PYEOF'
from collections import Counter
import re, os

with open(os.environ['_TEL_REPAIR_LOG']) as f:
    lines = f.readlines()

tool_counts = Counter()
repair_types = Counter()

for line in lines:
    m = re.match(r'\[(.+?)\] repaired: (.+)', line)
    if m:
        tool = m.group(1)
        repairs = m.group(2).split(', ')
        tool_counts[tool] += 1
        for r in repairs:
            # 提取类型前缀（冒号前的部分）
            rtype = r.split(':')[0] if ':' in r else r
            repair_types[rtype] += 1

total = len(lines)
print(f"Total repairs: {total}")
print("")
print("By tool:")
for tool, count in tool_counts.most_common():
    print(f"  {tool}: {count}")
print("")
print("By repair type:")
for rtype, count in repair_types.most_common():
    print(f"  {rtype}: {count}")

# Suggestion engine
print("")
print("─" * 40)
if total > 0:
    top_tool, top_count = tool_counts.most_common(1)[0]
    top_type, type_count = repair_types.most_common(1)[0]
    rate = (top_count / total) * 100
    print(f"💡 Suggestion:")
    print(f"   Highest failure: {top_tool} ({top_count}/{total}, {rate:.0f}%)")
    print(f"   Most common issue: {top_type} ({type_count} times)")
    if rate > 30:
        print(f"   Action: Review {top_tool} schema — consider stricter pre-validation")
    elif top_type == "unwrapped_autolink":
        print(f"   Action: Check path fields — markdown autolink leaking into paths")
    elif top_type == "parsed_string_array":
        print(f"   Action: Schema may be too strict on array types — review field definition")
    elif top_type == "removed_null":
        print(f"   Action: Optional fields receiving null — mark as truly optional or provide defaults")
    elif top_type == "unwrapped_singleton":
        print(f"   Action: Model may be wrapping single args — review tool schema for unneeded nesting")
    elif top_type == "wrapped_string_to_array":
        print(f"   Action: Array fields receiving strings — check schema type definitions")
    else:
        print(f"   Action: Monitor trend — if persistent, update repair rules or schema")
print("─" * 40)
PYEOF
    echo ""
    ;;

  *)
    echo "Usage: bash telemetry.sh [dir] <log|report> [event]"
    ;;
esac
