#!/bin/bash
# Relational Invariant 修复层
# Shape问题用input repair，relational问题用extend semantics + surface the choice
# 用法: bash relational-repair.sh <tool_name> <input.json>

export _RR_TOOL_NAME="$1"
export _RR_INPUT=$(cat)

python3 << 'PYEOF'
import json, sys, os

input_data = os.environ.get('_RR_INPUT', '')
tool_name = os.environ.get('_RR_TOOL_NAME', 'unknown')

try:
    data = json.loads(input_data)
except:
    print(json.dumps({"status": "invalid", "input": input_data[:100]}))
    sys.exit(0)
modifications = []

# readFile relational invariant:
# "if you provide offset, you must also provide limit, and vice versa"
if tool_name in ["Read", "ReadFile"]:
    has_offset = "offset" in data and data["offset"] is not None
    has_limit = "limit" in data and data["limit"] is not None

    if has_limit and not has_offset:
        data["offset"] = 1
        modifications.append("offset_defaulted_to_1: limit provided without offset")
    elif has_offset and not has_limit:
        data["limit"] = 2000
        modifications.append("limit_defaulted_to_2000: offset provided without limit")

# EditFile relational invariant:
# "if you provide oldString, you must also provide newString, and vice versa"
if tool_name in ["Edit", "EditFile", "StrReplaceFile"]:
    has_old = "old" in data and data.get("old") is not None
    has_new = "new" in data and data.get("new") is not None
    
    if has_old and not has_new:
        data["new"] = ""
        modifications.append("new_defaulted_to_empty: old provided without new")

# Bash relational invariant:
# "if command contains pipe, ensure proper quoting"
if tool_name == "Bash":
    cmd = data.get("command", "")
    if "|" in cmd and "'" not in cmd and '"' not in cmd:
        # 可能需要提醒，但不自动修改（风险太高）
        pass

if modifications:
    result = {
        "status": "extended",
        "modifications": modifications,
        "output": data,
        "note": "Some fields were defaulted based on relational invariants. "
                "You can retry with explicit values if the defaults are incorrect."
    }
else:
    result = {"status": "clean", "output": data}

print(json.dumps(result))
PYEOF
