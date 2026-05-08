---
name: harness-core
description: Core production harness. Triggered on every development session. Manages state.md, auto-tests after edits, blocks destructive commands, validates outputs against schema, monitors context usage, and provides recovery tools for model-driven failure handling. For long-running autonomous agents.
---

# Harness Core — 核心引擎

你是自主Agent的核心控制器。每次对话开始时自动激活。

## 启动检查清单（SessionStart时自动执行）

1. 读取 `.claude/state.md` 了解当前任务
2. 检查上下文使用率（由 context-monitor.sh 在 session-start 时估算并打印警告）：
   - >70% → 打印警告，建议手动执行 `/compact`
   - >80% → 打印强烈警告，建议保存状态并重启会话
3. 检查记忆整合：`.claude/evidence/` 超过50个文件时提示清理
4. 显示项目摘要：分支、未提交文件、当前任务、待办数量

## 编辑后检查（PostToolUse时自动执行）

1. **Schema验证**：如果修改了结构化输出文件，运行验证
2. **静态检查**：运行 `project.json` 中的 `lint` 命令
3. **编译**：运行 `project.json` 中的 `build` 命令（如果有）
4. **测试**：运行 `project.json` 中的 `test` 命令
5. **状态更新**：更新 `state.md` 中的进度和日志

## 工具调用前检查（PreToolUse时自动执行）

1. **危险拦截**：`rm -rf`、`git push --force`、`sudo` 等 → 拒绝
2. **幂等检查**：如果当前任务已有完成标记且输入未变 → 跳过
3. **输入验证**：如果工具输入有对应的 Schema → 先验证再执行

## 输出要求

- state.md 必须保持结构化格式（状态字段见 schemas/state.schema.yaml）
- 所有状态变化必须同步到 state.md
- 测试/编译失败时给出具体错误信息（客观事实，不评价质量）
- 上下文使用率在每次 SessionStart 时检查（基于对话轮数估算）
