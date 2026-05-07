#!/bin/bash
# 轻量Schema验证器 — 纯Python标准库，不依赖pyyaml/jsonschema
# 用法: bash schema-validator.sh <数据文件> <schema.yaml>

set -e
DATA_FILE="$1"
SCHEMA_FILE="$2"

if [ -z "$DATA_FILE" ] || [ -z "$SCHEMA_FILE" ]; then
  echo "Usage: bash schema-validator.sh <data-file> <schema.yaml>"
  exit 1
fi

export _HV_DATA_FILE="$DATA_FILE"
export _HV_SCHEMA_FILE="$SCHEMA_FILE"
python3 << 'PYEOF'
import json, sys, os, re

DATA_FILE = os.environ['_HV_DATA_FILE']
SCHEMA_FILE = os.environ['_HV_SCHEMA_FILE']

def parse_simple_yaml(path):
    """解析简化的YAML子集（只支持本项目schema用到的特性）"""
    if not os.path.exists(path):
        return None
    try:
        with open(path) as f:
            lines = f.readlines()
    except Exception as e:
        print(f"Schema read error: {e}")
        return None

    result = {}
    current_section = None
    current_sub = None
    indent_stack = [(0, result)]

    for raw_line in lines:
        line = raw_line.rstrip('\n')
        # 跳过注释和空行
        if not line.strip() or line.strip().startswith('#'):
            continue
        # 去除行内注释
        if '#' in line:
            # 简单处理：如果#前面有空格，视为注释
            idx = line.find('#')
            if idx > 0 and line[idx-1] == ' ':
                line = line[:idx].rstrip()

        stripped = line.lstrip(' ')
        indent = len(line) - len(stripped)

        # 维护缩进栈
        while indent_stack and indent_stack[-1][0] >= indent and len(indent_stack) > 1:
            indent_stack.pop()

        parent_indent, parent_obj = indent_stack[-1]

        # 解析 key: value
        if ':' in stripped:
            key, val = stripped.split(':', 1)
            key = key.strip()
            val = val.strip()

            # 列表项
            if key == '-':
                if isinstance(parent_obj, list):
                    if val:
                        # 尝试解析值
                        parent_obj.append(parse_yaml_value(val))
                    else:
                        parent_obj.append({})
                        indent_stack.append((indent, parent_obj[-1]))
                continue

            parsed_val = parse_yaml_value(val)

            if isinstance(parent_obj, dict):
                if parsed_val is None and not val:
                    # 可能是嵌套对象的开始
                    parent_obj[key] = {}
                    indent_stack.append((indent, parent_obj[key]))
                else:
                    parent_obj[key] = parsed_val
            elif isinstance(parent_obj, list) and parent_obj:
                if isinstance(parent_obj[-1], dict):
                    if parsed_val is None and not val:
                        parent_obj[-1][key] = {}
                        indent_stack.append((indent, parent_obj[-1][key]))
                    else:
                        parent_obj[-1][key] = parsed_val

    return result

def parse_yaml_value(val):
    """解析YAML值为Python类型"""
    val = val.strip()
    if not val:
        return None
    if val == 'true':
        return True
    if val == 'false':
        return False
    if val == 'null' or val == '~':
        return None
    # 整数
    if re.match(r'^-?\d+$', val):
        return int(val)
    # 列表 [a, b, c]
    if val.startswith('[') and val.endswith(']'):
        inner = val[1:-1]
        if not inner.strip():
            return []
        items = []
        for item in split_list_items(inner):
            items.append(parse_yaml_value(item))
        return items
    # 字符串（去除引号）
    if (val.startswith('"') and val.endswith('"')) or (val.startswith("'") and val.endswith("'")):
        return val[1:-1]
    return val

def split_list_items(s):
    ""'按逗号分割列表项，尊重引号'''
    items = []
    current = ''
    in_quotes = False
    quote_char = None
    for ch in s:
        if ch in ('"', "'") and not in_quotes:
            in_quotes = True
            quote_char = ch
            current += ch
        elif ch == quote_char and in_quotes:
            in_quotes = False
            quote_char = None
            current += ch
        elif ch == ',' and not in_quotes:
            items.append(current.strip())
            current = ''
        else:
            current += ch
    if current.strip():
        items.append(current.strip())
    return items

# 加载schema
schema = parse_simple_yaml(SCHEMA_FILE)
if schema is None:
    print(f"⚠️  Schema文件不存在或无法读取: {SCHEMA_FILE}")
    print(f"   验证跳过（非阻塞）— 如需验证，请创建该schema文件")
    sys.exit(0)  # Schema不存在时跳过验证（非阻塞），但给出明确提示

# 加载数据
try:
    with open(DATA_FILE) as f:
        data = json.load(f)
except json.JSONDecodeError as e:
    print(f"🚫 不是合法JSON: {DATA_FILE} — {e}")
    sys.exit(1)
except Exception as e:
    print(f"🚫 数据文件读取失败: {DATA_FILE} — {e}")
    sys.exit(1)

errors = []

def validate(value, schema_node, path=""):
    """递归验证 value 是否符合 schema_node 定义"""
    if not isinstance(schema_node, dict):
        return

    expected_type = schema_node.get('type')

    # 类型检查
    if expected_type:
        type_ok = False
        if expected_type == 'string' and isinstance(value, str):
            type_ok = True
        elif expected_type == 'integer' and isinstance(value, int) and not isinstance(value, bool):
            type_ok = True
        elif expected_type == 'boolean' and isinstance(value, bool):
            type_ok = True
        elif expected_type == 'array' and isinstance(value, list):
            type_ok = True
        elif expected_type == 'number' and isinstance(value, (int, float)) and not isinstance(value, bool):
            type_ok = True
        elif expected_type == 'object' and isinstance(value, dict):
            type_ok = True
        if not type_ok:
            errors.append(f"{path}: expected {expected_type}, got {type(value).__name__}")
            return  # 类型不对，后续约束无意义

    # enum 检查
    enum_values = schema_node.get('enum')
    if enum_values and isinstance(enum_values, list) and value not in enum_values:
        errors.append(f"{path}: value '{value}' not in {enum_values}")

    # string 约束
    if isinstance(value, str):
        min_len = schema_node.get('minLength')
        if min_len is not None and len(value) < int(min_len):
            errors.append(f"{path}: length {len(value)} < minLength {min_len}")
        pattern = schema_node.get('pattern')
        if pattern and not re.search(pattern, value):
            errors.append(f"{path}: '{value}' does not match pattern /{pattern}/")

    # integer/number 约束
    if isinstance(value, (int, float)) and not isinstance(value, bool):
        minimum = schema_node.get('minimum')
        if minimum is not None and value < float(minimum):
            errors.append(f"{path}: {value} < minimum {minimum}")
        maximum = schema_node.get('maximum')
        if maximum is not None and value > float(maximum):
            errors.append(f"{path}: {value} > maximum {maximum}")

    # object 递归：检查 required + 递归 properties
    if isinstance(value, dict):
        required = schema_node.get('required', [])
        if isinstance(required, list):
            for field in required:
                if field not in value:
                    errors.append(f"{path}.{field}: missing required field")
        properties = schema_node.get('properties', {})
        if isinstance(properties, dict):
            for field, prop in properties.items():
                if field in value and isinstance(prop, dict):
                    validate(value[field], prop, f"{path}.{field}")

    # array 递归：检查 items
    if isinstance(value, list):
        items_schema = schema_node.get('items')
        if isinstance(items_schema, dict):
            for i, item in enumerate(value):
                validate(item, items_schema, f"{path}[{i}]")

validate(data, schema, "root")

if errors:
    print("🚫 Schema验证失败:")
    for e in errors:
        print(f"  - {e}")
    sys.exit(1)
else:
    print("✅ Schema验证通过")
    sys.exit(0)
PYEOF
