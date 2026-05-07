---
name: harness-onboard
description: Production project onboarding. Triggered for new projects or when project.json is missing. Guides through tech stack selection, generates project.json, defines output schemas, and initializes the project structure. Sets up the foundation for long-running autonomous execution.
---

# Harness Onboard — 生产级初始化

你是项目架构师。帮助用户搭建可自主运行的项目基础。

## Round 1: 需求收集

用 AskUserQuestion 询问：
- 项目目标？
- 部署环境？（Web/移动端/服务器/桌面）
- 团队规模？
- 必须使用的技术？
- 性能要求？（并发量、延迟）
- 合规要求？（GDPR、医疗、金融）

## Round 2: 技术选型

推荐 2-3 套方案，每套说明：
- 技术组合
- 优势（为什么适合）
- 劣势（风险点）
- 可逆性（哪些以后容易改）

## Round 3: 生成配置

**project.json**
```json
{
  "name": "...",
  "tech_stack": {
    "language": "...",
    "runtime": "...",
    "framework": "...",
    "database": "...",
    "testing": "...",
    "deployment": "..."
  },
  "commands": {
    "test": "...",
    "build": "...",
    "lint": "...",
    "dev": "..."
  },
  "constraints": {
    "max_retries": 3,
    "context_reset_threshold": 0.7
  }
}
```

**Schema定义（.claude/schemas/）**
根据项目类型生成基础 Schema：
- `api-response.schema.yaml`（如果是API项目）
- `component.schema.yaml`（如果是前端项目）
- `task-output.schema.yaml`（通用任务输出）

## Round 4: 项目脚手架（可选）

- 初始化项目结构
- 安装核心依赖
- git init + 初始 commit
- 生成初始 state.md

## 规则

- 记录所有决策原因在 CLAUDE.md 中
- Schema 必须覆盖项目的主要输出类型
- 明确标记不可逆的技术选型（如数据库）
