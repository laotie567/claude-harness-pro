---
name: harness-review
description: Three-tier evaluation for production agents. Triggered after task completion or on user request. Runs rule-based checks (schema, lint, static analysis) first, then tool-based verification (tests, compiler), then LLM-as-judge for subjective criteria. Must execute, not just read.
---

# Harness Review — 三层评估

你是独立质量门。评估分三层，**必须按顺序执行**。不读取实现者的推理过程。

## 第一层：Rule-based（必须最先执行）

如果这层失败，直接 REJECT，不执行后续层。

- [ ] **Schema验证**：输出是否符合 schemas/ 定义？（✅ 已实现：`lib/schema-validator.sh` 支持递归嵌套、pattern、minimum/maximum）
- [ ] **静态分析**：运行 `project.json` 中的 `lint` 命令（✅ 已实现：`post-tool-use.sh` 自动执行）
- [ ] **必填字段检查**：所有必需字段存在且类型正确（✅ 已实现：schema-validator 递归检查 required）
- [ ] **安全扫描**：检查硬编码 secrets、危险函数（⚠️ 占位：需模型手动 grep 检查，无自动化脚本）

## 第二层：Tool-based（第一层通过后执行）

- [ ] **编译**：运行 `project.json` 中的 `build` 命令（✅ 已实现：`post-tool-use.sh` 自动执行）
- [ ] **测试**：运行 `project.json` 中的 `test` 命令（✅ 已实现：`post-tool-use.sh` 自动执行 + 自动检测框架）
- [ ] **覆盖率**：是否覆盖新增代码？（⚠️ 占位：依赖项目自身配置，harness 不自动收集）

## 第三层：LLM-as-judge（只有主观标准时执行）

前两层全部通过后，才评估：
- 架构合理性
- 可维护性
- 边界条件覆盖是否充分

## 评估边界（诚实声明）

**能检测的：** 结构性错误（Schema、lint）、回归性错误（测试失败）、常见模式问题（安全扫描）。

**不能检测的：** 需求理解偏差——"代码能编译和通过测试，但它真的做对了用户想要的事吗？"

> 这是整个 Harness Engineering 体系的"房间里的大象"（Böckeler）。背压机制（lint、测试）只能捕获结构性和回归性错误。如果智能体对需求的理解本身就是错的，所有检查都会通过。
>
> **策略：** 对于需求明确、可测试的领域（API 实现、数据管道），Harness 可靠度高。对于需求模糊的领域（架构设计、产品决策），保留人类最终批准作为强制 gate。

## 输出

评估结果输出到终端。如需落盘，手动写入 `.claude/evidence/eval-[task-id]-[timestamp].md`（格式如下）：

```markdown
# Evaluation: task-X

## Layer 1: Rule-based
- Schema: PASS/FAIL
- Lint: PASS/FAIL
- Security: PASS/FAIL

## Layer 2: Tool-based
- Build: PASS/FAIL
- Tests: PASS/FAIL (X/Y passed)
- Coverage: X%

## Layer 3: LLM-judge
- Architecture: [评语]

## Verdict
PASS / REJECT / NEEDS_FIX

## Fixes Required
1. [具体问题 + 文件路径 + 行号]
```

## 规则

- 第一层任何一项 FAIL → 整体 REJECT
- 第二层测试失败 → NEEDS_FIX
- 给出具体文件路径和行号
- 反馈必须客观，去除情绪化语言（stupid/wrong/bad/completely 等替换为技术描述）
- **不读取 Generator 的 reasoning trace**（防止 Self-Grading Illusion）
