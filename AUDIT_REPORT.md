# 全面审查报告 — 2026-05-06

> 在安装和正式开发前，对全套 33 个文件进行的系统性质量审查。

---

## 修复状态（2026-05-07 更新）

| 问题 | 状态 | 说明 |
|------|------|------|
| S1. retry-wrapper.sh 退出码丢失 | ✅ 已修复 | 当前代码已改为先捕获 `$?` 再判断 |
| S2. schema-validator 依赖 pyyaml | ✅ 已修复 | 当前代码用纯 Python 自实现 YAML 解析 |
| S3. tool-repair 修复3/4空实现 | ✅ 已修复 | 当前代码已实现 repair_wrapped_singleton 和 repair_bare_string_for_array |
| S4. idempotency md5 跨平台 | ✅ 已修复 | 当前代码有 compute_hash 函数（md5sum/md5/降级） |
| S5. post-tool-use timeout 不检查存在性 | ✅ 已修复 | hooks/ 版本已改为委托 lib/，lib/ 版本检查 `command -v timeout` |
| S6. 测试输出污染 stdout | ✅ 已修复 | hooks/ 委托 lib/，lib/ 版本用临时文件 + 仅显示最后20行 |
| S7. pre-tool-use stdin 解析 | ✅ 已修复 | 支持嵌套 input.command 格式 + 降级 grep |
| M1-M10 | ✅ 已修复 | 见各文件修改记录 |
| L1-L13 | ✅ 已修复 | 见各文件修改记录 |
| **第二轮根因修复** | | |
| R1. heredoc stdin 冲突 | ✅ 已修复 | tool-repair/relational-repair/feedback-formatter 三个脚本 stdin 完全失效，改用环境变量 |
| R2. schema-validator 浅校验 | ✅ 已修复 | 重写为递归校验，支持嵌套/pattern/minimum/maximum/items |
| R3. schema gate 对象错误 | ✅ 已修复 | post-tool-use 按 schema 类型分发到正确数据文件 |
| R4. 文档漂移 | ✅ 已修复 | 清理 settings.local.json、过期文件引用、harness-review 承诺对齐 |
| **第三轮闭环审计** | | |
| R5. install.sh 空环境失败 | ✅ 已修复 | 追加 gitignore 前添加 mkdir -p 创建父目录 |
| R6. check-stop.sh 无法持久化 session_end | ✅ 已修复 | 模板增加 session_end 字段 + hook 支持插入缺失字段 |
| R7. 默认安装 schema gate 不落地 | ✅ 已修复 | 新建 project.schema.yaml + 补充 number 类型支持 |
| R8. 上下文管理文档承诺过高 | ✅ 已修复 | 所有文档改为准确描述警告行为，不再声称自动 compact/dump |
| R9. test_coverage_min 未接线 | ✅ 已修复 | 从 project.json 模板中移除 |
| R10. settings.local.json 残留 | ✅ 已修复 | 删除文件 |
| **第四轮契约审计** | | |
| R11. project.schema.yaml 无 required 约束 | ✅ 已修复 | schema 保持宽松（有意设计），修正 SKILL.md "必须填写"→"建议填写" |
| R12. 自动化回归测试缺失 | ⏭ 跳过 | 经评估：hook mock 成本高、bash -n + 手动验证够用、按需再补 |
| **第五轮恢复链路审计** | | |
| R13. Recovery "自动触发"描述不准确 | ✅ 已修复 | 文档改为准确描述模型驱动流程：hook 检测+展示，模型决策+执行 |
| R14. 其余 3 份 schema 未进入运行时 | — 不修 | 有意设计：state/tool-call/task-output 为参考契约，非自动 gate |
| R15. state.md Markdown 与 schema 无解析桥接 | — 不修 | 已知设计选择，加解析器属于过度工程化 |

---

## 🔴 严重问题（必须修复，影响核心功能）

### S1. retry-wrapper.sh — 经典 shell 错误码丢失 bug

**位置：** 第16-19行

```bash
if bash -c "$CMD" 2>&1; then
  exit 0
fi
EXIT=$?          # ← BUG: $? 永远是 0（if 语句的成功），不是命令的失败码
```

**影响：** 重试耗尽时永远返回 0，调用方以为命令成功了。

**修复：** 用 `||` 捕获错误码。

---

### S2. schema-validator.sh — 依赖非标准库 pyyaml

**位置：** 第14行 `import yaml`

**问题：** 文档声称"纯标准库，不依赖外部 python/jsonschema"，但 `yaml` 不是 Python 标准库。用户环境如果没有 `pyyaml`，整个 Schema 验证链失效。

**影响：** 核心功能（三层评估的 Layer 1）在大多数环境中无法工作。

**修复：** 改用纯 bash 解析 YAML，或优雅降级。

---

### S3. tool-repair.sh — 修复3和修复4是空实现

**位置：**
- `repair_wrapped_singleton` (第70-81行) — 只有 `pass`，无任何逻辑
- `repair_bare_string_for_array` (第84-98行) — 递归遍历但无转换逻辑

**影响：** 5 种 shape repair 只有 3 种真正工作（null 移除、字符串化数组解析、autolink 解包）。

**修复：** 实现修复3和修复4，或从文档中移除声称。

---

### S4. idempotency.sh — 跨平台 md5 命令不兼容

**位置：** 第18行、第34行

```bash
HASH=$(git diff --shortstat 2>/dev/null | md5 || echo "nogit")
```

**问题：** `md5` 是 macOS 命令，Linux 上是 `md5sum`。在 Linux 上会失败。

**影响：** Linux 用户无法使用幂等性检查。

**修复：** 检测平台，使用正确的命令。

---

### S5. post-tool-use.sh — `timeout` 命令在 macOS 上可能不存在

**位置：** 第30行、第47行、第70行

**问题：** macOS 默认没有 `timeout`，需要安装 `coreutils`（`brew install coreutils`）。如果命令不存在，lint/build/test 全部失败。

**影响：** macOS 全新环境无法运行自动化验证。

**修复：** 检测 `timeout` 是否存在，不存在则直接运行命令。

---

### S6. post-tool-use.sh — 测试失败时输出污染 stdout

**位置：** 第70行

```bash
if timeout 120 bash -c "$TEST_CMD" 2>&1; then
```

**问题：** 测试失败时，测试框架的所有输出（可能几十/几百行）被打印到 stdout，污染 Harness 的输出。

**影响：** 模型被大量测试输出淹没，难以定位真正错误。

**修复：** 测试输出重定向到临时文件，只显示摘要。

---

### S7. pre-tool-use.sh — Hook 输入格式假设错误

**位置：** 第5行

```bash
CMD=$(echo "$INPUT" | python3 -c "import json,sys; print(json.load(sys.stdin).get('command',''))" 2>/dev/null || echo "")
```

**问题：** 假设 stdin 是包含 `command` 字段的 JSON。Claude Code 的 PreToolUse hook 实际传递的格式不确定，如果格式不匹配，所有检查（危险拦截、幂等性）被静默跳过。

**影响：** 安全拦截可能在关键时刻失效。

**修复：** 增加格式校验和显式错误输出。

---

## 🟡 中等问题（影响可用性或跨平台兼容性）

### M1. context-monitor.sh — `bc` 命令依赖

**位置：** 第18-19行

**问题：** 使用 `bc` 进行浮点计算。某些精简环境可能没有 `bc`。

**修复：** 用整数运算替代浮点。

---

### M2. install.sh — 全局安装复制了项目级 CLAUDE.md 模板

**位置：** 第21-23行

```bash
if [ ! -f "$HOME/.claude/CLAUDE.md" ]; then
  cp "$SCRIPT_DIR/project/CLAUDE.md" "$HOME/.claude/CLAUDE.md"
fi
```

**问题：** `project/CLAUDE.md` 是模板（有空字段），不适合作为全局 CLAUDE.md。全局安装应该提供通用的 Harness 说明，而非项目特定模板。

---

### M3. project/CLAUDE.md — 引用了已删除的 Agent 角色

**位置：** 第21-23行

**问题：** 仍提到 Planner/Generator/Evaluator 三个角色，但 Agents 定义文件已被删除。

---

### M4. install.sh — 没有复制参考文档

**问题：** `docs/HARNESS_GARDENING.md`、`docs/LITE.md` 等参考文档不被安装器复制。用户安装后看不到这些文档。

---

### M5. telemetry.sh — suggestion 的 repair type 名称不匹配

**位置：** suggestion 逻辑（第70-78行）

```bash
elif top_type == "autolink":        # ← 实际是 "unwrapped_autolink"
elif top_type == "parsed_string_array":  # ← 实际是 "parsed_string_array:..."
```

**问题：** suggestion 检查的 type 名称与 tool-repair.sh 实际记录的名称不匹配，导致 suggestion 永远不会命中 autolink 和 string_array 分支。

---

### M6. state.schema.yaml — 初始 state.md 缺少 `version` 字段

**问题：** schema 要求 `version` 字段（enum: ["1.0"]），但 install.sh 生成的初始 state.md 没有 version 字段，验证会失败。

---

### M7. post-tool-use.sh — `sed` 修改不存在的字段

**位置：** 第80行

```bash
sed -i.bak "s/^- updated:.*/- updated: $(date '+%Y-%m-%d %H:%M:%S')/"
```

**问题：** 如果 state.md 中没有 `- updated:` 字段，sed 不做任何事，不会添加新行。

---

### M8. install.sh 生成的 state.md — 没有 `updated` 字段

**问题：** 与 M7 相关。初始 state.md 没有 `- updated:`，导致 post-tool-use 的更新操作无效。

---

### M9. post-tool-use.sh — 三段重复代码读取 project.json

**位置：** 第18-25行、第35-42行、第52-59行

**问题：** 同样的 `python3 -c` 代码重复了 3 次，读取 lint/build/test 命令。应该只读一次。

---

### M10. tool-repair.sh — 硬编码了内部文件名

**位置：** 第4行

```bash
# 来源: /Users/sasa/Downloads/deepseekv4打败opus4.7.txt
```

**问题：** 生产代码中不应出现个人文件路径。

---

## 🟢 轻微问题（建议改进）

### L1. harness-core SKILL — "每5轮检查一次"与实现不符

**位置：** harness-core SKILL 第38行

**问题：** 声称"上下文使用率每5轮检查一次"，但 context-monitor.sh 没有实现轮数计数逻辑。

---

### L2. dag-engine.sh — DAG 解析正则过于严格

**位置：** 第28行

**问题：** 如果 Plans.md 格式稍有偏差（如额外空格），解析失败且无提示。

---

### L3. schema-validator.sh — Schema 不存在时"静默通过"

**位置：** 第22行 `sys.exit(0)`

**问题：** Schema 文件损坏或不存在时验证通过，问题被隐藏。

---

### L4. harness-recovery SKILL — "5种 Shape Repair"声明不准确

**问题：** 实际只有 3 种真正工作（修复3和修复4是空实现）。

---

### L5. tool-repair.sh — `repair_log` 路径是相对的

**位置：** 第13行 `.claude/evidence/tool-repairs.log`

**问题：** 如果脚本不在项目根目录运行，日志写到错误位置。

---

### L6. memory-consolidation.sh — 阈值与 harness-core SKILL 不一致

**位置：** 第14行 `COUNT -lt 20` vs harness-core SKILL "超过50个文件时提示"

**问题：** 实际清理阈值（20）与提示阈值（50）不一致。

---

### L7. feedback-formatter.sh — 中英文混合输出

**位置：** 标题 "Objective Feedback" 是英文，其他输出是中文。

**问题：** 风格不一致，但不影响功能。

---

### L8. relational-repair.sh — 工具名别名可能不匹配

**位置：** 第23行 `"ReadFile" or "Read"`

**问题：** Claude Code 的实际工具名是 `ReadFile`（没有 `Read`）。多余别名无害但多余。

---

### L9. state.schema.yaml — `progress` 类型为 string

**问题：** 设计意图可能是 integer（百分比），但定义为 string。

---

### L10. harness-recovery SKILL — 遥测命令未给出

**位置：** "运行遥测报告查看统计"但没有具体命令。

**修复：** 应写为 `bash .claude/lib/telemetry.sh report`

---

### L11. harness-onboard SKILL — 声称生成 `api-response.schema.yaml`

**问题：** 模板中没有这个文件，需要用户自己创建或 onboard 生成。

---

### L12. post-tool-use.sh — 默认测试命令检测顺序

**位置：** 第62-65行

```bash
[ -f "package.json" ] && TEST_CMD="npm test"
[ -f "pytest.ini" ] && TEST_CMD="pytest"
```

**问题：** 如果同时存在 package.json 和 pytest.ini，只有 npm test 会被选中（因为后面的条件不会覆盖前面的）。应该用 if-elif。

---

### L13. settings.json — `permissions` 字段格式不确定

**问题：** Claude Code CLI 是否支持 `permissions.allow/deny/ask` 字段？官方文档可能只支持简单的 hooks 注册。

---

## 修复优先级

| 优先级 | 问题 | 原因 |
|--------|------|------|
| **P0** | S1-S7 | 核心功能 bug，必须立即修复 |
| **P1** | M1-M10 | 跨平台兼容性、引用一致性 |
| **P2** | L1-L13 | 建议改进，不影响核心功能 |
