#!/bin/bash
# PostToolUse Hook — 编辑后自动验证
# 自动运行 Schema + Lint + Build + Test，更新状态

set -e
PROJECT_DIR="$(pwd)"

# 一次性读取 project.json 中的所有命令
LINT_CMD=""
BUILD_CMD=""
TEST_CMD=""
if [ -f "$PROJECT_DIR/project.json" ]; then
  COMMANDS_JSON=$(python3 -c "
import json, sys
try:
    d=json.load(open('project.json'))
    c=d.get('commands',{})
    print(json.dumps({'lint': c.get('lint',''), 'build': c.get('build',''), 'test': c.get('test','')}), end='')
except Exception as e:
    print(json.dumps({'lint':'','build':'','test':''}), end='')
" 2>/dev/null || echo '{"lint":"","build":"","test":""}')
  LINT_CMD=$(echo "$COMMANDS_JSON" | python3 -c "import json,sys; print(json.load(sys.stdin).get('lint',''))")
  BUILD_CMD=$(echo "$COMMANDS_JSON" | python3 -c "import json,sys; print(json.load(sys.stdin).get('build',''))")
  TEST_CMD=$(echo "$COMMANDS_JSON" | python3 -c "import json,sys; print(json.load(sys.stdin).get('test',''))")
fi

# 1. Schema验证 — 只验证有对应数据文件的 schema
VALIDATOR="$PROJECT_DIR/.claude/lib/schema-validator.sh"
if [ -f "$VALIDATOR" ]; then
  # project.json 有对应 schema 时才验证
  if [ -f "$PROJECT_DIR/project.json" ] && [ -f "$PROJECT_DIR/.claude/schemas/project.schema.yaml" ]; then
    bash "$VALIDATOR" "$PROJECT_DIR/project.json" "$PROJECT_DIR/.claude/schemas/project.schema.yaml" || true
  fi
fi

# 2. Lint
if [ -n "$LINT_CMD" ]; then
  echo ""
  echo "🔍 Lint: $LINT_CMD"
  if command -v timeout >/dev/null 2>&1; then
    timeout 60 bash -c "$LINT_CMD" >/dev/null 2>&1 && echo "  ✅ Lint通过" || echo "  ⚠️ Lint失败"
  else
    bash -c "$LINT_CMD" >/dev/null 2>&1 && echo "  ✅ Lint通过" || echo "  ⚠️ Lint失败"
  fi
fi

# 3. Build
if [ -n "$BUILD_CMD" ]; then
  echo ""
  echo "🔨 Build: $BUILD_CMD"
  if command -v timeout >/dev/null 2>&1; then
    timeout 120 bash -c "$BUILD_CMD" >/dev/null 2>&1 && echo "  ✅ Build通过" || echo "  ⚠️ Build失败"
  else
    bash -c "$BUILD_CMD" >/dev/null 2>&1 && echo "  ✅ Build通过" || echo "  ⚠️ Build失败"
  fi
fi

# 4. Test — 输出到临时文件，只显示摘要
if [ -z "$TEST_CMD" ]; then
  if [ -f "package.json" ]; then
    TEST_CMD="npm test"
  elif [ -f "pytest.ini" ] || [ -f "pyproject.toml" ] || [ -f "setup.py" ]; then
    TEST_CMD="pytest"
  elif [ -f "Cargo.toml" ]; then
    TEST_CMD="cargo test"
  elif [ -f "go.mod" ]; then
    TEST_CMD="go test ./..."
  fi
fi
if [ -n "$TEST_CMD" ]; then
  echo ""
  echo "🧪 Test: $TEST_CMD"
  TEST_LOG=$(mktemp)
  if command -v timeout >/dev/null 2>&1; then
    if timeout 120 bash -c "$TEST_CMD" >"$TEST_LOG" 2>&1; then
      echo "  ✅ 测试通过"
    else
      TEST_EXIT=$?
      echo "  ❌ 测试失败（退出码 $TEST_EXIT）"
      echo ""
      echo "  --- 最后 20 行输出 ---"
      tail -20 "$TEST_LOG" | sed 's/^/  /'
      echo "  ---------------------"
    fi
  else
    if bash -c "$TEST_CMD" >"$TEST_LOG" 2>&1; then
      echo "  ✅ 测试通过"
    else
      TEST_EXIT=$?
      echo "  ❌ 测试失败（退出码 $TEST_EXIT）"
      echo ""
      echo "  --- 最后 20 行输出 ---"
      tail -20 "$TEST_LOG" | sed 's/^/  /'
      echo "  ---------------------"
    fi
  fi
  rm -f "$TEST_LOG"
  echo ""
fi

# 5. 更新state.md时间戳
if [ -f "$PROJECT_DIR/.claude/state.md" ]; then
  NOW=$(date '+%Y-%m-%d %H:%M:%S')
  if grep -q "^\- updated:" "$PROJECT_DIR/.claude/state.md" 2>/dev/null; then
    sed -i.bak "s/^\- updated:.*/\- updated: $NOW/" "$PROJECT_DIR/.claude/state.md" 2>/dev/null || true
    rm -f "$PROJECT_DIR/.claude/state.md.bak"
  else
    # 在 ## Current 区块后添加 updated 字段
    sed -i.bak "/^## Current/a\\- updated: $NOW" "$PROJECT_DIR/.claude/state.md" 2>/dev/null || true
    rm -f "$PROJECT_DIR/.claude/state.md.bak"
  fi
fi

exit 0
