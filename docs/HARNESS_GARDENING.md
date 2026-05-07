# Harness Gardening — 维护与修剪指南

> Harness 不是设计完就稳定的产物，它处于持续的自我侵蚀压力下。每次模型升级都可能让某些组件变死重。
>
> 来源：Anthropic 实证（context reset 在 Opus 4.5 必要，在 Opus 4.6 变死重）、claude-code-harness v4.2（6/7 变更被动追上游）。

---

## 一、Harness 生命周期

```
诞生 → 成长 → 瘦身 → 过时 → 被替换
  │       │       │       │
  │       │       │       └─ 新模型/harness 范式出现
  │       │       └─ 去掉不再承重的组件
  │       └─ 添加补偿机制应对模型弱点
  └─ 基于当前模型能力设计
```

**周期：约一个模型代际（3-6 个月）。**

这意味着：你今天的 harness 在半年后可能需要大规模重构。这不是失败，是常态。

---

## 二、每次模型升级后的压测清单

当 Claude Code 或底层模型发布新版本时，按以下顺序检查：

### 1. Tool Repair 率是否下降？

```bash
bash .claude/lib/telemetry.sh report
```

- **Repair 率 < 10%** → 模型 Tool Calling 精度显著提升，考虑减少 repair 规则
- **Repair 率 10-30%** → 正常范围，保持现有规则
- **Repair 率 > 30%** → 模型精度退化或契约设计有问题，需要诊断

### 2. Context Reset 是否仍然必要？

- 新模型是否仍然存在"上下文焦虑"（接近上限时提前收尾）？
- 如果新模型的 compaction 质量 > 80%，context reset 可能变成死重
- **测试方法：** 让一个长任务（>50 轮对话）自主运行，观察是否因上下文问题中断

### 3. 重试次数是否减少？

- 检查 `.claude/evidence/` 中的重试日志
- 如果新模型首次成功率显著提升，可降低 `max_retries`（如从 3 降到 2）

### 4. 哪些 Hook 变成死重？

- Claude Code 新版本是否内置了类似功能？（如 PreCompact hook 是 CC 2.1.105 新增的）
- 如果宿主平台已原生支持，去掉自定义实现
- **参考：** claude-code-harness v4.2 的 7 项变更中 6 项是追上游

### 5. 自我演化检查

- 运行 `harness sync`（如有）是否破坏自身配置？
- 是否有"自伤"事故？记录并修复

---

## 三、组件分类

按"与模型/平台的关系"分类，明确维护策略：

### 永久组件（与模型无关）

| 组件 | 为什么永久 | 维护策略 |
|------|-----------|---------|
| state.md 管理 | 状态管理是 harness 的本质 | 持续优化格式，不删除 |
| 幂等性标记 | 防止重复执行是通用需求 | 随项目演进调整检测精度 |
| 危险拦截（rm -rf 等） | 安全约束与模型能力无关 | 永不删除，只增加新规则 |
| DAG 计划 | 任务分解是通用工程实践 | 不依赖特定模型特性 |

### 模型补偿组件（可能随模型进化过时）

| 组件 | 补偿的模型弱点 | 过期信号 | 过期后的处理 |
|------|--------------|---------|------------|
| tool-repair.sh | Tool Calling shape 错误 | Repair 率 < 5% | 保留框架，减少具体规则 |
| context-monitor.sh | 上下文焦虑/提前收尾 | 新模型 compaction > 80% | 降级为警告，不强制 reset |
| feedback-formatter.sh | 情绪化语言 | 模型输出更客观 | 放宽过滤强度 |

### 平台依赖组件（随 Claude Code 版本变化）

| 组件 | 依赖的平台特性 | 维护策略 |
|------|--------------|---------|
| pre-tool-use.sh | PreToolUse Hook | 每次 CC 升级检查 hook 协议 |
| post-tool-use.sh | PostToolUse Hook | 每次 CC 升级检查 hook 协议 |
| session-start.sh | SessionStart Hook | 每次 CC 升级检查 hook 协议 |
| check-stop.sh | CheckStop Hook | 每次 CC 升级检查 hook 协议 |
| settings.json | Hook 注册机制 | 每次 CC 升级检查配置格式 |

---

## 四、Harness 维护节奏

| 频率 | 动作 | 预计耗时 |
|------|------|---------|
| 每周 | 运行 telemetry.sh，观察趋势 | 2 分钟 |
| 每月 | 检查 evidence 目录大小，触发记忆整合 | 5 分钟 |
| 每模型代际（3-6月） | 完整跑一遍压测清单 | 1-2 小时 |
| 每年 | 评估是否需要重写 harness | 半天 |

---

## 五、故障模式分类法

根据 claude-code-harness v4.2 的实证，提炼常见故障模式：

| 类型 | 示例 | 根因 | 预防 |
|------|------|------|------|
| **上游追变** | Hook 协议改变导致失效 | 宿主平台升级 | 关注 CC release notes，预留迁移时间 |
| **自伤** | sync 命令删除自身配置 | harness 内部逻辑缺陷 | 双层 guard（shell 测试 + 结构测试）|
| **模型补偿过时** | context reset 在新模型上无效 | 模型能力进化 | 压测清单 #2 |
| **隐式假设失效** | 假设路径格式为 Unix | 跨平台使用 | 显式标注环境要求 |
| **价值观冲突** | 日文强制响应对中文用户 | harness 携带设计者价值观 | 文档中声明文化预设 |
| **stdin 数据流丢失** | `echo \| python3 << heredoc` 中 heredoc 抢占 stdin | bash 语义：heredoc 优先于 pipe | 用环境变量传递数据，不要同时用 pipe 和 heredoc |
| **浅校验假象** | schema-validator 只查顶层字段 | 未实现递归校验 | 端到端测试：喂实际输入验证输出 |

---

## 六、核心原则

> **"好的 harness 不应以完全消除人类输入为目标，而应将人类输入引导到最重要的地方。"**
>
> — Birgitta Böckeler

Harness Gardening 就是那个人类输入的"最重要的地方"之一。每 3-6 个月花 1-2 小时修剪死重、验证假设、适应新模型——这比让 harness 腐烂后重写要便宜得多。
