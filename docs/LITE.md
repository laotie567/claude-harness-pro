# Claude Harness Pro — Lite 版（个人开发者）

> 你不需要 30 个文件。个人开发者的最小可行 Harness 只需要 5 个文件 + 3 条纪律。
>
> 来源：deusyu 个人开发者分析、lalitm 实践经验、HumanLayer 六杠杆。

---

## 核心文件（5 个）

```
├── CLAUDE.md              # 项目约定（≤60 行）
├── project.json           # 技术栈配置
├── Plans.md               # 开发计划
└── .claude/
    ├── settings.json      # 基础 Hook 注册
    └── state.md           # 当前状态
```

---

## 1. CLAUDE.md（≤60 行）

```markdown
# [项目名]

## 技术栈
- 语言：[如 TypeScript]
- 框架：[如 React + Vite]
- 测试：[如 Vitest]

## 命令
- 测试：`npm test`
- 构建：`npm run build`
-  lint：`npm run lint`

## 约定
- 文件不超过 150 行
- 不用 console.log，用结构化日志
- API 路由用 RESTful 命名

## 禁止
- rm -rf /
- git push --force
- sudo
```

**为什么 ≤60 行：** HumanLayer 实证——超过 60 行效果反而下降。

---

## 2. project.json

```json
{
  "name": "my-app",
  "tech_stack": {
    "language": "TypeScript",
    "framework": "React + Vite"
  },
  "commands": {
    "test": "npm test",
    "build": "npm run build",
    "lint": "npm run lint"
  },
  "constraints": {
    "max_retries": 3
  }
}
```

---

## 3. Plans.md + state.md

由 Claude 自动维护。你只需要说：
```
我要做 [功能]
```
Claude 自动写入 Plans.md，更新 state.md。

---

## 不需要的（团队版才有）

| 团队版组件 | 为什么个人不需要 |
|-----------|---------------|
| DAG 引擎 | 你一次只做一件事 |
| 自动化垃圾回收 | 手动问"这段代码丑吗？"就够了 |
| 多智能体编排 | 单人不需要协商 |
| Sprint 合同 | 没有 Evaluator 角色 |
| 复杂 Schema 验证 | 基础 lint + 测试足够 |
| 遥测系统 | 肉眼观察比数据报告更直接 |

---

## 三条核心纪律

### 纪律 1：设计先行

先想清楚要什么，再让 AI 实现。

> "在脑子里没有代码的脉络时，就不可能和智能体进行有效沟通。"
> — lalitm

- 写 Plans.md 之前，先在纸上/脑中画出功能边界
- 对模糊需求说"不"，要求明确后再开始

### 纪律 2：重构节奏

每完成一批代码后，问自己：

> "这段代码丑吗？"

- 不是追求完美，是保持**可理解性**
- 三天后的你就是另一个人——要为"未来的自己"写可读的代码
- AI 擅长写代码，也擅长重构。如果你在用 AI 工业化生成代码，就必须持续重构

### 纪律 3：关键决策日志

新建 `DECISIONS.md`：

```markdown
# 决策日志

## 2026-05-06: 为什么选 PostgreSQL 而不是 SQLite
- 需要并发写入
- 未来可能需要多实例部署
- SQLite 在测试环境保留
```

**为什么：** 个人开发者没有团队 Slack 传递隐性知识。三天后你会忘记为什么选 A 不选 B。

---

## 何时升级到团队版？

| 信号 | 说明 |
|------|------|
| 多人协作 | 需要 DAG 分解和状态同步 |
| 长时间无人值守 | 需要自动化验证和故障恢复 |
| 复杂项目（>10 个模块）| 需要架构约束和模块化 |
| 重复出现的模式错误 | 需要 linter 和机械化执行 |

---

## 与团队版的关系

```
Lite 版 ──→ 团队版
  │         │
  5 文件    30 文件
  3 纪律    7 层架构
  手动管理   自动化
  设计先行   约束先行
```

Lite 版不是"降级"，而是**正确的起点**——正如 HumanLayer 所说："简单开始，按需添加。"
