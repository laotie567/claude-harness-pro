# Claude Harness Pro — 生产级自主Agent Harness

一套让 Claude Code 能够**长时间无人值守自主运行**的 Harness。基于 Harness Engineering 7层架构 + DeepSeek Tool-Repair 实战经验。

> 核心洞察："the harness is where you mediate between distributions."

---

## 环境要求

本 Harness 当前针对以下环境设计：
- **操作系统**：macOS（已测试）
- **AI 平台**：Claude Code CLI
- **语言**：中文/英文 Skill 触发词
- **Shell**：bash（Hooks 依赖 bash 特性）

**已知限制：**
- Windows 路径格式可能需要适配
- 其他 AI 平台（Cursor/Windsurf/Codex CLI）需要重新设计 Hooks
- 模型升级后部分补偿组件可能过时（详见 `docs/HARNESS_GARDENING.md`）

**个人开发者？** 从 `docs/LITE.md` 开始——只需 5 个文件。

---

## 安装

```bash
# 1. 全局安装（只需一次）
bash install.sh --global

# 2. 项目初始化（每个项目一次）
cd 你的项目目录
bash /path/to/claude-harness-pro/install.sh --project
```

安装后你的项目会多出：
```
├── CLAUDE.md              # 项目约定（需要你编辑）
├── project.json           # 技术栈配置（需要你编辑）
├── Plans.md               # 开发计划（Claude 自动维护）
└── .claude/
    ├── settings.json      # Hook 注册
    ├── state.md           # 当前状态（Claude 自动维护）
    ├── hooks/             # 生命周期钩子（不接触）
    ├── lib/               # 引擎脚本（不接触）
    ├── schemas/           # 结构约束（不接触）
    └── skills/            # Skill 文件（全局链接）
```

### 编辑 project.json（唯一需要你做的一次性配置）

```json
{
  "name": "my-app",
  "tech_stack": {
    "language": "TypeScript",
    "framework": "React + Vite",
    "database": "PostgreSQL",
    "testing": "Vitest"
  },
  "commands": {
    "test": "npm test",
    "build": "npm run build",
    "lint": "npm run lint"
  },
  "constraints": {
    "max_retries": 3,
    "context_reset_threshold": 0.7
  }
}
```

**建议填写**：`test` 命令（未配置时自动检测框架：npm test / pytest / cargo test / go test），其他可选。

---

## 5个核心 Skill

| Skill | 触发词 | 功能 |
|-------|--------|------|
| **harness-core** | 任何开发对话 | 状态管理、三层评估、危险拦截、上下文监控 |
| **harness-plan** | "plan"、"我要做"、"分解" | DAG分解、任务简报 |
| **harness-review** | "review"、"检查"、任务完成 | 三层评估（规则→工具→LLM） |
| **harness-onboard** | "初始化"、"新项目" | 技术选型、配置生成 |
| **harness-recovery** | 错误、失败、"修复" | Tool Repair + 重试 + 幂等 + Context Reset |

你不需要接触 `hooks/`、`lib/`、`schemas/`。日常只需自然语言对话 + 编辑 `project.json`。

---

## 日常使用（像和人说话一样）

### 场景1：开始一个新功能

```
你: 我要做一个用户登录功能，需要邮箱+密码验证，JWT token
```

Claude 自动触发 **harness-plan**：
1. 问你可能遗漏的需求
2. 把需求拆成 DAG（3-10个步骤，含依赖关系）
3. 写入 Plans.md
4. 更新 state.md，开始实现第一步

### 场景2：实现过程中

Claude 自动执行每一步后，**PostToolUse Hook 自动运行**：
- Lint → Build → Test（命令从 `project.json` 读取，无配置时自动检测框架）

如果测试失败，Claude 读取失败摘要后决定是否进入恢复流程（**harness-recovery**）：
1. 去除情绪化语言，保留客观错误（`feedback-formatter.sh`）
2. 重试修复（最多3次，`retry-wrapper.sh`）
3. 3次都失败则标记为 FAILED，继续下一个任务

> 注：恢复流程由模型驱动，不是 hook 自动化。Hook 负责检测失败并打印摘要，模型决定后续动作。

### 场景3：检查进度

```
你: 现在做到哪了
```

Claude 读取 state.md，显示：
```
📋 当前状态
- 分支: feature/auth
- 正在做: task-3 实现登录API
- 进度: 60%
- 待办: 2 个任务
```

### 场景4：审查代码

```
你: review 一下刚才写的代码
```

Claude 执行三层评估：
- **Layer 1**：Schema 递归验证（✅ 自动） + Lint（✅ 自动） + 安全扫描（⚠️ 需模型手动检查）
- **Layer 2**：Build（✅ 自动） + Test（✅ 自动） + 覆盖率（⚠️ 依赖项目配置）
- **Layer 3**：LLM 审查（仅主观标准）

### 场景5：自主运行模式

```
你: 自主模式：实现用户登录功能，完成后告诉我结果
```

Claude 进入无人值守循环：Plan → 实现 → 验证 → 模型决定 Repair/重试 → 下一步，直到完成。

> 注：验证由 hook 自动执行，但 Repair 和重试由模型驱动——Claude 读取失败输出后决定后续动作。

### 场景6：上下文满了

>70% 打印上下文警告，建议执行 `/compact` 或结束会话。上下文重置需手动操作（hook 无法自动执行 `/compact`）。

---

## DeepSeek 经验整合

### Tool Input Repair Layer

当模型调用工具时，输入可能有 5 种常见 shape 错误：
- `null` 给可选字段 → 移除该字段
- `字符串化数组` → 解析为真实数组
- `单参数包在{}中` → 解包
- `裸字符串替代数组` → 包装为数组
- `路径中的 markdown autolink` → 解包

修复顺序（关键）：`null-removal` → `stringified-array-parse` → `singleton-unwrap` → `bare-string-wrap` → `autolink-unwrap`

策略：**validate-then-repair**（先尝试原样解析，失败才修复），不是 preprocess-then-validate。

数据传递：stdin 通过环境变量传入 Python（避免 heredoc 与 pipe 的 stdin 冲突）。

### Relational Invariant

字段独立有效但组合关系不对时，补默认值并**透明告知**模型：
- `readFile({path, limit: 30})` 缺 offset → 默认补 `offset=1`，返回 Note
- `editFile({path, old: "foo"})` 缺 new → 默认补 `new: ""`，返回 Note
- 不是静默修复

### Schema 验证

递归校验嵌套对象，支持：
- 必填字段（required）递归检查
- 类型检查（string/integer/number/boolean/array/object）
- 正则约束（pattern）、枚举（enum）
- 数值范围（minimum/maximum）、字符串长度（minLength）
- 数组元素递归校验（items）

---

## 故障排查

```bash
# 查看修复日志
cat .claude/evidence/tool-repairs.log

# 查看遥测统计
bash .claude/lib/telemetry.sh report

# 重置状态
rm .claude/state.md && claude
# 然后说："帮我恢复项目状态"

# 手动触发记忆整合
bash .claude/lib/memory-consolidation.sh
```

---

## 快速参考

| 你说 | Claude 做什么 |
|------|-------------|
| "我要做 [功能]" | Plan → 拆DAG → 开始实现 |
| "现在做到哪了" | 显示当前状态 |
| "review 一下" | 三层评估 |
| "自主模式" | 无人值守循环 |
| "初始化项目" | Onboard → 技术选型 |
| "跳过 [任务]" | 调整DAG |
| "修复 [错误]" | Recovery → 重试 |

---

## 文件结构

```
.claude/
├── skills/           # 5个核心Skill（自然语言触发）
├── hooks/            # 4个生命周期Hook（薄壳，委托 lib/）
├── schemas/          # 4个YAML Schema
├── lib/              # 10个底层引擎
│   ├── tool-repair.sh           # 5种shape修复（环境变量传参）
│   ├── relational-repair.sh     # 关系型默认补全（环境变量传参）
│   ├── schema-validator.sh      # 递归结构验证（嵌套/pattern/min-max）
│   ├── retry-wrapper.sh         # 指数退避重试
│   ├── idempotency.sh           # 幂等性标记
│   ├── context-monitor.sh       # 上下文监控（轮次计数）
│   ├── feedback-formatter.sh    # 客观反馈格式化
│   ├── dag-engine.sh            # 拓扑排序
│   ├── memory-consolidation.sh  # 记忆整合
│   └── telemetry.sh             # 修复率遥测
└── settings.json     # Hook 注册
.gitignore            # 排除 state.md、evidence/、*.bak
FIX_REPORT.md         # 最新修复报告
AUDIT_REPORT.md       # 审计报告（含修复状态标注）
```

---

## 控制论架构

基于 Böckeler 的 Guides × Sensors 框架，每个组件的分类：

| 组件 | 引导器/前馈 | 传感器/反馈 | 计算性 | 推理性 |
|------|------------|------------|--------|--------|
| pre-tool-use.sh（危险拦截） | — | ✅ | ✅ | — |
| post-tool-use.sh（lint/test） | — | ✅ | ✅ | — |
| schema-validator.sh | — | ✅ | ✅ | — |
| feedback-formatter.sh | — | ✅ | ✅ | — |
| tool-repair.sh | ✅ | ✅ | ✅ | — |
| harness-core SKILL | ✅ | ✅ | — | ✅ |
| harness-review SKILL | — | ✅ | — | ✅ |
| harness-plan SKILL | ✅ | — | — | ✅ |

> **引导器（前馈）**：在智能体行动之前引导，提高首次成功概率。
> **传感器（反馈）**：在智能体行动之后观测，启用自我纠正。
> **计算性**：确定性、快速、便宜（CPU），每次提交都跑。
> **推理性**：语义分析、慢、贵（LLM），选择性运行。
>
> 单独用任何一种都不行——只有反馈 = 反复犯同样错误；只有前馈 = 不知道规则是否生效。

---

## 自主运行循环

```
Plan → Generate → Tool Repair → Validate → Extend Semantics →
→ Recovery（重试/幂等）→ State Update → Context Monitor → 循环
```

每个工具调用都经过 Tool Repair Layer（hook 层检测并打印修复建议），实际修复由模型驱动执行。

---

**详细设计文档**：见 `docs/POSTMORTEM.md`（复盘报告）、`docs/ROADMAP.md`（迭代路线图）、`CONTEXT_ANALYSIS.md`（上下文分析）。
