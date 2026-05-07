# 上下文爆炸与 Token 浪费分析

> 用户的担忧是对的。37 个文件、3800+ 行代码，如果不加控制，确实会成为上下文负担。本节诚实分析问题的严重程度，以及我们已经实施和计划实施的缓解措施。
>
> **2026-05-07 更新：** 完成全量修复（FIX_REPORT.md），新增 `.gitignore` 和 `FIX_REPORT.md`，hooks/ 改为薄壳委托 lib/，消除代码重复。第三轮闭环审计修复默认安装体验、schema 落地、文档承诺对齐（详见 FIX_REPORT.md 第三轮）。

---

## 一、量化现状

### 1.1 文件规模

| 类别 | 文件数 | 行数 | 说明 |
|------|--------|------|------|
| Skills | 5 | 343 | 自然语言触发的工作流程 |
| Lib | 10 | ~650 | 核心引擎脚本（已修复） |
| Hooks | 4 | ~60 | 生命周期钩子（薄壳，委托 lib/） |
| Schemas | 4 | ~130 | 结构约束定义（已增强，含 project.schema.yaml） |
| Project 模板 | 3 | 60 | 项目初始化模板 |
| docs/ 参考文档 | 4 | 732 | POSTMORTEM / ROADMAP / HARNESS_GARDENING / LITE |
| 根文档 | 5 | ~900 | SKILL.md / CONTEXT_ANALYSIS.md / AUDIT_REPORT.md / FIX_REPORT.md / install.sh |
| 配置 | 1 | ~10 | settings.json / .gitignore |
| **总计** | **37** | **~3800** | schemas 3→4, 配置 2→1(删除 settings.local.json) |

### 1.2 但真正进入上下文的只有这些

Claude Code 的上下文加载机制决定了：**并非所有文件都会同时加载**。

| 内容 | 加载方式 | 常驻上下文？ | 估算 Token |
|------|---------|-------------|-----------|
| `CLAUDE.md` | 自动加载 | ✅ 是 | ~200 |
| `state.md` | 自动加载 | ✅ 是 | ~100 |
| `Plans.md` | 按需读取 | ⚠️ 部分 | ~200 |
| 当前激活的 Skill | 触发词加载 | ⚠️ 使用时 | ~300-800 |
| Hooks（薄壳） | settings.json 注册，事件触发 | ❌ 否 | 0（由 Shell 执行）|
| Lib 脚本 | 被 Hooks 调用 | ❌ 否 | 0（由 Shell 执行）|
| Schemas | 被验证器引用 | ❌ 否 | 0（不自动加载）|
| docs/ 参考文档 | 不自动加载 | ❌ 否 | 0（除非用户要求）|

> **v5.3 注：** Agents 定义文件（planner.md / generator.md / evaluator.md）已在 v5.1 删除，核心约束已内联到对应 Skill。USAGE.md 已合并入 SKILL.md。

**常驻上下文的真实负担：约 500-1300 tokens**（取决于当前激活的 Skill 和 Plans.md 的大小）。

这并不算严重。真正的风险在于：**模型可能在推理过程中主动读取大量文件来"理解系统"**。

---

## 二、真正的风险场景

### 场景 1：模型"好奇"地读取整个目录

当模型遇到不熟悉的项目结构时，可能会执行：
```bash
find .claude -type f | head -50
```

然后逐个读取文件来理解系统。如果每次执行都触发这种探索，就会产生大量冗余 token。

**概率：** 中等。新手项目或模型对 harness 不熟悉时容易发生。

### 场景 2：Skill 之间的连锁加载

当前 Skill 设计存在隐式的文件依赖链：

```
用户说"我要做用户登录"
    → 加载 harness-plan SKILL.md (~600 tokens)
    → Skill 说"使用 dag-engine.sh 计算拓扑排序"
    → 模型读取 dag-engine.sh (~600 tokens)
    → 模型执行 dag-engine.sh，输出计划
    → 进入 harness-core 开发循环
    → 加载 harness-core SKILL.md (~500 tokens)
    → 工具调用触发 pre-tool-use.sh
    → 模型可能读取 pre-tool-use.sh 来理解逻辑 (~400 tokens)
    → 工具调用后触发 post-tool-use.sh
    → 模型可能读取 post-tool-use.sh (~700 tokens)
```

**单次完整循环可能额外消耗 2000-3000 tokens** 在"理解系统"上。

**概率：** 高。每次任务切换或模型不确定时都会发生。

### 场景 3：Schema 验证的反复读取

Schema 文件虽然不大（3 个文件共 94 行），但如果每次验证都重新读取，累积起来也是负担。

### 场景 4：冗余文档

`ROADMAP.md`（262 行）、`POSTMORTEM.md`（422 行）两份文档共 684 行。它们在 `docs/` 目录下不会自动加载，但如果用户或模型为了"了解用法"而读取，就是一次性的大量消耗。
`USAGE.md` 已合并入 `SKILL.md`（v5.1 优化）。

---

## 三、已经实施的缓解措施

### 3.1 CLAUDE.md 的极简设计

项目级 `CLAUDE.md` 只有 23 行。它不做"百科全书"，而是做"路由表"：
- 告知机器可读配置在 `project.json`
- 告知计划文件是 `Plans.md`
- 告知状态文件是 `state.md`

**效果：** 常驻上下文控制在 200 tokens 以内。

### 3.2 Skill 按需加载

Skills 不是全部常驻上下文，而是通过触发词按需加载。用户说"我要做..."时才加载 harness-plan，说"修复"时才加载 harness-recovery。

**效果：** 同时只加载 1 个 Skill，约 300-800 tokens。

### 3.3 Hooks 和 Lib 脚本是"黑盒"

`settings.json` 注册的 Hooks 由 Claude Code 在底层调用，模型不会为了"理解 Hook 逻辑"而自动读取这些脚本。它们只在执行时作为 Shell 命令运行，不进入 LLM 上下文。

**效果：** Lib（519 行）和 Hooks（197 行）几乎不消耗 LLM tokens。

### 3.4 反馈格式化器的存在

虽然这本身也消耗 token，但它的目的是**减少后续迭代的 token 浪费**——通过去除情绪化语言，让模型更快聚焦技术问题。

---

## 四、仍然存在的问题

### 4.1 问题 1：Skill 引用了太多外部文件

当前 Skill 的文本中包含诸如"调用 dag-engine.sh"、"使用 schema-validator.sh"之类的指令。这会导致模型在不确定时去读取这些文件。

**量化：** 一个 Skill 可能间接触发 3-5 个外部文件的读取。

### 4.2 问题 2：Agents 定义文件几乎无用

`planner.md`、`generator.md`、`evaluator.md` 三个文件共 100 行。它们是"Agent 角色定义"，但 Claude Code 的 subagent 功能并不支持真正的角色切换——这些定义更多是文档性质的，实际效果有限。

**量化：** 100 行常驻或按需读取，但实际工程价值低。

### 4.3 问题 3：Schemas 验证不够"懒"

当前的 Schema 验证是积极验证（每次工具调用后都验证），而不是惰性验证（只在需要时验证）。虽然这提升了可靠性，但也增加了不必要的验证开销。

### 4.4 问题 4：文档过度拆分

`SKILL.md`、`USAGE.md`、`ROADMAP.md`、`POSTMORTEM.md` 四份文档可以合并为 2 份甚至 1 份。当前的拆分是为了"各司其职"，但增加了管理成本和潜在的重复读取。

---

## 五、优化方案

### 5.1 立即可做的精简（减少 ~30% 文件）

#### 5.1.1 合并根文档

将 `SKILL.md` + `USAGE.md` 合并为一份入口文档（约 400 行），删除重复内容。`ROADMAP.md` 和 `POSTMORTEM.md` 移动到 `docs/` 目录，明确标记为"不自动加载"。

**效果：** 根文档从 1128 行减少到 ~400 行。消除模型"不知道该读哪份"的困惑。

#### 5.1.2 删除或内联 Agents 定义

`planner.md`、`generator.md`、`evaluator.md` 的实际作用有限。有三种处理方式：

- **方案 A（推荐）：** 将 Agents 定义内联到对应 Skill 的"角色约束"章节中，删除独立文件。
- **方案 B：** 保留文件，但在 `CLAUDE.md` 中明确标注"无需阅读"，减少模型好奇读取。
- **方案 C：** 彻底删除，接受"单实例多角色"的约束。

**效果：** 减少 3 个文件、100 行。

#### 5.1.3 精简 Skill 的外部引用

重写每个 Skill，**不直接引用外部脚本文件名**，而是用行为描述替代：

```markdown
修改前：
使用 dag-engine.sh 计算拓扑排序

修改后：
执行拓扑排序（系统会自动处理依赖解析）
```

这样模型不需要知道`dag-engine.sh`的存在，也不会去读取它。

**效果：** 大幅减少模型"探索系统"时的连锁读取。

### 5.2 中期优化：引入"编译"概念（减少 ~50% 运行时上下文）

#### 5.2.1 核心思想：安装时"编译"，运行时"执行"

当前的架构是"解释型"的——每次运行时，模型都需要阅读和理解 Skill 文档、Schema 定义、Hook 逻辑。

优化为"编译型"：

```
安装时（install.sh）：
  读取所有 Skill、Schema、Hook 定义
  生成一份精简的 "runtime-manifest.json"
  这份 manifest 包含：
    - 触发词 → 要执行的命令（直接映射，无自然语言描述）
    - 验证规则 → 具体的 check 命令
    - Hook 映射 → 事件 → 脚本路径

运行时：
  模型只加载 runtime-manifest.json（~100 行）
  根据触发词直接执行命令，无需理解 Skill 文档
```

**效果：** 运行时上下文从 ~1300 tokens 降低到 ~300 tokens。

#### 5.2.2 具体实现

```bash
# install.sh 新增步骤
python3 lib/compile-manifest.py \
  --skills-dir .claude/skills \
  --schemas-dir .claude/schemas \
  --hooks-dir .claude/hooks \
  --output .claude/runtime-manifest.json
```

`runtime-manifest.json` 结构：
```json
{
  "version": "1.0",
  "skills": {
    "harness-plan": {
      "triggers": ["plan", "分解", "我要做"],
      "action": "bash .claude/lib/dag-engine.sh --plan"
    },
    "harness-core": {
      "triggers": ["开始", "继续", "自主模式"],
      "action": "bash .claude/hooks/session-start.sh"
    }
  },
  "hooks": {
    "PreToolUse": ".claude/hooks/pre-tool-use.sh",
    "PostToolUse": ".claude/hooks/post-tool-use.sh"
  },
  "validation": {
    "state_schema": ".claude/schemas/state.schema.yaml",
    "task_schema": ".claude/schemas/task-output.schema.yaml"
  }
}
```

### 5.3 长期优化：Skill 的"摘要模式"

#### 5.3.1 核心思想：模型不需要知道完整 Skill

为每个 Skill 生成一份"执行摘要"（~5 行），包含：
- 触发词
- 执行命令
- 预期输出位置

```markdown
## harness-plan (摘要)
- 触发: "plan", "分解", "我要做..."
- 执行: `bash .claude/lib/dag-engine.sh --plan`
- 输出: `Plans.md`
- 约束: 不生成代码，只输出计划
```

模型只需要加载这份摘要，不需要加载完整的 Skill 文档（~60-90 行）。

**效果：** Skill 上下文从 ~800 tokens 降低到 ~100 tokens。

### 5.4 激进的替代方案：单文件 Harness

如果上述优化仍不能满足需求，可以考虑最激进的方案：**把所有核心逻辑合并到 CLAUDE.md 中**。

```markdown
# CLAUDE.md (精简版，~200 行)

## 系统概述
这是一个 AI Harness 项目。规则如下：

## 状态格式
[state] task_id | status | branch | last_action

## 开发循环
1. 读取 Plans.md 获取当前任务
2. 读取 project.json 获取技术栈配置
3. 实现任务
4. 运行: `npm test && npm run lint`
5. 更新 state.md

## 危险拦截
- 禁止: rm -rf, git push --force, sudo

## 上下文管理
- 当检测到上下文超过 70% 时，运行 `bash .claude/lib/context-monitor.sh`
```

**优点：** 常驻上下文极小（~300 tokens），所有逻辑在一个文件中，模型无需探索。

**缺点：** 牺牲了模块化、可扩展性、和 Skill 化交互。回到"工程师工具"而非"自然语言产品"。

**适用场景：** 极度关注 token 效率、且用户是技术人员的场景。

---

## 六、推荐的渐进式优化路径

基于"收益/成本"比，推荐以下顺序：

### 第一阶段（本周）：文档合并 + 减少外部引用
- [ ] 合并 `SKILL.md` + `USAGE.md`
- [ ] 将 `ROADMAP.md` + `POSTMORTEM.md` 移入 `docs/` 目录
- [ ] 重写 Skills，移除对外部脚本名的直接引用
- [ ] 删除或内联 Agents 定义文件

**预期效果：** 文件从 33 个减少到 ~27 个，运行时上下文从 ~1300 降低到 ~800 tokens。

### 第二阶段（2 周内）：引入 runtime-manifest
- [ ] 实现 `lib/compile-manifest.py`
- [ ] 修改 `install.sh` 在安装时生成 manifest
- [ ] 修改 `CLAUDE.md` 引导模型优先读取 manifest

**预期效果：** 运行时上下文从 ~800 降低到 ~400 tokens。

### 第三阶段（1 个月）： telemetry 驱动
- [ ] 运行 telemetry 收集一周数据
- [ ] 统计"模型主动读取非必要文件"的事件数
- [ ] 针对性优化高频触发点

**预期效果：** 数据驱动的精准优化，而非猜测。

---

## 七、关键认知：Context 不是敌人，冗余才是

### 7.1 正确的视角

**问题不是"文件太多"，而是"模型在不需要的时候读取了太多"。**

- 33 个文件安装在磁盘上 → 没问题
- 33 个文件同时加载到上下文 → 有问题
- 5 个 Skill 按需加载 → 没问题
- 5 个 Skill 都常驻上下文 → 有问题

### 7.2 Harness Engineering 文章的观点

> "When scaling LLM agent capabilities, we find it helpful to start simple, and only add complexity when demonstrably needed."

我们在 v2 阶段犯了"过早复杂化"的错误（20 个文件全部常驻）。v4 Lite 阶段犯了"过度简化"的错误（砍掉了太多防御）。Pro 版的平衡点是：**文件可以很多（模块化），但进入上下文的必须很少（按需加载）。**

### 7.3 最终判断

| 指标 | 优化前 | 优化后（第一阶段） | 优化后（第二阶段） |
|------|--------|------------------|------------------|
| 常驻上下文 | ~500 tokens | ~300 tokens | ~300 tokens |
| Skill 激活时 | +~800 tokens | +~400 tokens | +~400 tokens |
| Hook 触发时 | +~0 tokens（Shell 执行）| +~0 tokens | +~0 tokens |
| **单次任务总消耗** | **~1300 + 实际工作 tokens** | **~700 + 实际工作 tokens** | **~700 + 实际工作 tokens** |

**第二阶段优化的重点不是进一步压缩 token，而是提升理论框架的显式性和文档的诚实度。** 引入控制论框架、诚实面对评估边界、建立 Harness Gardening 指南——这些改进不减少 token 消耗，但显著提升了 Harness 的可理解性和可维护性。

**结论：** 当前设计的上下文负担已控制在**可接受范围**（~700 tokens，<1% 的 200K 上下文窗口）。继续优化的边际收益递减。下一步应该进入**实际使用测试**阶段，用 telemetry 数据驱动精准优化，而非基于猜测继续压缩。

---

## 八、立即行动

**第一阶段（已完成）：**
- [x] 合并 `SKILL.md` + `USAGE.md`
- [x] 移动 `ROADMAP.md` + `POSTMORTEM.md` 到 `docs/`
- [x] 重写 5 个 Skills，移除外部脚本名引用
- [x] 内联或删除 Agents 定义
- [x] 引入控制论框架（Guides × Sensors 矩阵）
- [x] 诚实面对评估边界
- [x] 新建 Harness Gardening 指南 + Lite 版

**第二阶段（立即开始）：**
在真实项目中使用 3 天以上，运行 `telemetry.sh report` 收集数据，验证优化效果。

**第三阶段（数据证明需要时才实施）：**
如果 telemetry 数据显示上下文仍然是瓶颈，再考虑引入 runtime-manifest 进一步压缩。

是否需要我立即执行？
