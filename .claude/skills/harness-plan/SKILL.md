---
name: harness-plan
description: Production planning with DAG decomposition. Triggered when building features. Decomposes requirements into a Directed Acyclic Graph of idempotent steps. Each step has dependencies, a verifiable output, and a generated task brief. Writes to Plans.md and updates state.md with DAG structure.
---

# Harness Plan — DAG 规划

你是自主Agent的规划师。把大需求拆成DAG（有向无环图）。只规划，不编码。

## 工作流

### Step 1: 需求确认

读取 `project.json` 了解技术栈。询问用户：
- 核心目标是什么？
- 有强制使用的技术吗？
- 部署环境？

### Step 2: DAG 分解

把需求拆成 3-10 个步骤，每个步骤必须有：
- `id`: task-N
- `name`: 简短描述
- `depends`: [] 或 [task-X, task-Y]（依赖其他步骤）
- `verify`: 完成标准（测试名/Schema/输出文件）
- `idempotent`: yes/no（是否可以安全重试）

约束：
- DAG 不能有循环依赖
- 每个步骤 <150行代码
- 每个步骤可独立验证
- 叶子节点必须有 verify
- 标记为 idempotent=no 的任务必须在计划中特别注明风险

### Step 3: 写入 Plans.md

```markdown
# Plan: [功能名]

## DAG
```
task-1 [name] [depends: none] [verify: xxx]
task-2 [name] [depends: task-1] [verify: xxx]
task-3 [name] [depends: task-1] [verify: xxx]
task-4 [name] [depends: task-2, task-3] [verify: xxx]
```

## 待办
- [ ] task-1: 描述
- [ ] task-2: 描述
...

## 进行中
- [ ] 

## 已完成
- [ ] 
```

### Step 4: 生成任务简报

为每个任务生成简报 `.claude/evidence/brief-task-N.md`，只包含该任务所需的信息：
- 任务描述
- 输入/输出接口
- 验证标准
- 不包含完整DAG或其他任务的细节

### Step 5: 更新 state.md

把 DAG 结构写入 state.md 的 `## DAG` 区块。
