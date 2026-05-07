#!/bin/bash
# Tool Input Repair Layer — 工具输入修复引擎
# 核心设计: validate-then-repair（不是preprocess-then-validate）
# 来源: DeepSeek v3 Tool Calling 社区讨论
# 用法: cat input.json | bash tool-repair.sh <tool_name> <schema.yaml>

set -e

export _TR_TOOL_NAME="${1:-unknown}"
export _TR_SCHEMA_FILE="${2:-}"
export _TR_INPUT=$(cat)

# 使用PROJECT_DIR确定repair_log路径
PROJECT_DIR="$(pwd)"
export _TR_REPAIR_LOG="$PROJECT_DIR/.claude/evidence/tool-repairs.log"
mkdir -p "$(dirname "$_TR_REPAIR_LOG")"

python3 << 'PYEOF'
import json, re, sys, os

input_data = os.environ.get('_TR_INPUT', '')
tool_name = os.environ.get('_TR_TOOL_NAME', 'unknown')
schema_file = os.environ.get('_TR_SCHEMA_FILE', '')
repair_log = os.environ.get('_TR_REPAIR_LOG', '.claude/evidence/tool-repairs.log')

try:
    data = json.loads(input_data)
except json.JSONDecodeError as e:
    print(f"{{\"status\":\"invalid_json\",\"error\":\"{str(e)}\"}}")
    sys.exit(1)

repairs_applied = []

# 修复1: null可选字段 → 完全移除该字段
def repair_null_optional(obj):
    if not isinstance(obj, dict):
        return obj
    result = {}
    for k, v in list(obj.items()):
        if v is None:
            repairs_applied.append(f"removed_null:{k}")
            continue
        if isinstance(v, dict):
            result[k] = repair_null_optional(v)
        elif isinstance(v, list):
            result[k] = [repair_null_optional(i) if isinstance(i, dict) else i for i in v]
        else:
            result[k] = v
    return result

# 修复2: 字符串化的JSON数组 → 解析为真实数组
def repair_stringified_arrays(obj):
    if isinstance(obj, str):
        if obj.startswith('[') and obj.endswith(']'):
            try:
                parsed = json.loads(obj)
                if isinstance(parsed, list):
                    repairs_applied.append(f"parsed_string_array:{obj[:30]}")
                    return parsed
            except:
                pass
    elif isinstance(obj, dict):
        for k, v in list(obj.items()):
            obj[k] = repair_stringified_arrays(v)
    elif isinstance(obj, list):
        for i, v in enumerate(obj):
            obj[i] = repair_stringified_arrays(v)
    return obj

# 修复3: 单参数被包在{}中 → 解包
# 启发式：如果输入是一个单键对象，且键名是常见的包装键，解包其值
WRAPPER_KEYS = {'input', 'value', 'data', 'arg', 'argument', 'param', 'parameter'}
def repair_wrapped_singleton(obj):
    if isinstance(obj, dict) and len(obj) == 1:
        key = list(obj.keys())[0]
        if key.lower() in WRAPPER_KEYS:
            val = obj[key]
            repairs_applied.append(f"unwrapped_singleton:{key}")
            return val
    # 递归处理嵌套
    if isinstance(obj, dict):
        for k, v in list(obj.items()):
            obj[k] = repair_wrapped_singleton(v)
    elif isinstance(obj, list):
        for i, v in enumerate(obj):
            obj[i] = repair_wrapped_singleton(v)
    return obj

# 修复4: 裸字符串替代数组 → 包装为数组
# 启发式：如果字段名暗示数组（以s结尾、包含list/array等），且值是字符串，包装为数组
ARRAY_HINTS = re.compile(r'(paths|files|items|args|params|list|array|names|keys|values|commands|tags)$', re.I)
def repair_bare_string_for_array(obj, path=""):
    if isinstance(obj, dict):
        for k, v in list(obj.items()):
            if isinstance(v, str) and not v.startswith('[') and ARRAY_HINTS.search(k):
                obj[k] = [v]
                repairs_applied.append(f"wrapped_string_to_array:{k}")
            else:
                obj[k] = repair_bare_string_for_array(v, f"{path}.{k}")
    elif isinstance(obj, list):
        for i, v in enumerate(obj):
            obj[i] = repair_bare_string_for_array(v, f"{path}[{i}]")
    return obj

# 修复5: Markdown auto-link unwrap (路径字段)
def repair_markdown_autolink(obj):
    if isinstance(obj, str):
        m = re.match(r'^(.*/)?\[(.+?)\]\(https?://[^)]+\)$', obj)
        if m:
            repaired = m.group(1) + m.group(2) if m.group(1) else m.group(2)
            repairs_applied.append(f"unwrapped_autolink:{obj[:40]}")
            return repaired
    elif isinstance(obj, dict):
        for k, v in list(obj.items()):
            obj[k] = repair_markdown_autolink(v)
    elif isinstance(obj, list):
        for i, v in enumerate(obj):
            obj[i] = repair_markdown_autolink(v)
    return obj

# 运行修复（顺序很重要）
original = json.dumps(data)

# Step 1: 移除null可选字段
data = repair_null_optional(data)

# Step 2: 解析字符串化数组（必须在裸字符串包装之前）
data = repair_stringified_arrays(data)

# Step 3: 解包单参数包裹
data = repair_wrapped_singleton(data)

# Step 4: 裸字符串包装为数组（必须在字符串化数组解析之后）
data = repair_bare_string_for_array(data)

# Step 5: Markdown auto-link unwrap
data = repair_markdown_autolink(data)

repaired = json.dumps(data)
was_repaired = original != repaired

# 记录修复日志
if was_repaired:
    with open(repair_log, 'a') as f:
        f.write(f"[{tool_name}] repaired: {', '.join(repairs_applied)}\n")
    print(f"{{\"status\":\"repaired\",\"repairs\":{json.dumps(repairs_applied)},\"output\":{repaired}}}")
else:
    print(f"{{\"status\":\"clean\",\"output\":{repaired}}}")
PYEOF
