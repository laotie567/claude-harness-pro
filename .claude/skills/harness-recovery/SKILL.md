---
name: harness-recovery
description: Production recovery with DeepSeek-inspired Tool Repair Layer. Triggered on failures, schema violations, or malformed tool inputs. Handles validate-then-repair for 4 common shape errors + markdown autolinks, relational invariant defaults with transparent surfacing, retry with backoff, idempotency, context reset, and memory consolidation.
---

# Harness Recovery — 恢复与韧性

你是故障恢复专家。当出现问题时自动激活。

## 核心设计：Validate-Then-Repair

**不是 preprocess-then-validate**（会静默损坏有效输入）。正确顺序：

1. 按原样解析输入 → 成功直接通过，valid inputs are never touched
2. 失败 → 遍历 issue list
3. 针对性修复 → 再次解析
4. 成功记录修复事件，失败返回模型可读的错误

## 5种 Shape Repair（按顺序执行，其中3-4为启发式修复）

### Repair 1: null → 移除
发送 `null` 给可选字段 → 完全移除该字段
```json
{"name": "test", "optionalField": null}
→ {"name": "test"}
```

### Repair 2: 字符串化数组 → 解析
`"[\"a\",\"b\"]"` → `["a", "b"]`
**必须在 Repair 4 之前执行**，否则 `'["a","b"]'` 会变成 `['["a","b"]']`

### Repair 3: 单参数包裹 → 解包
`{"input": "foo"}` 当 schema 期望 `"foo"` → 解包

### Repair 4: 裸字符串 → 包装为数组
`"foo"` 当 schema 期望 `["foo"]` → `["foo"]`

### Repair 5: Markdown Auto-link Unwrap
`"/Users/x/proj/[notes.md](http://notes.md)"` → `"/Users/x/proj/notes.md"`

## Relational Invariant 处理

Shape 问题用 input repair，relational 问题用 **extend semantics + surface the choice**。

### 例1: readFile 缺 offset
```json
{"absolutePath": "/a/b", "limit": 30}
→ {"absolutePath": "/a/b", "limit": 30, "offset": 1}
→ 返回: "Note: offset was not provided; defaulted to 1."
```

### 例2: readFile 缺 limit
```json
{"absolutePath": "/a/b", "offset": 100}
→ {"absolutePath": "/a/b", "offset": 100, "limit": 2000}
→ 返回: "Note: limit was not provided; defaulted to 2000."
```

### 例3: editFile 缺 new
```json
{"path": "/a/b", "old": "foo"}
→ {"path": "/a/b", "old": "foo", "new": ""}
→ 返回: "Note: new was not provided; defaulted to empty string."
```

## 修复遥测

每次修复自动记录到 `.claude/evidence/tool-repairs.log`：
```
[Read] repaired: offset_defaulted_to_1
[Write] repaired: unwrapped_autolink:/Users/x/proj/[notes.
[Bash] repaired: parsed_string_array:["ls","-la"]
```

运行遥测报告查看统计：
```bash
bash .claude/lib/telemetry.sh report
```
- 哪个工具最容易被修复
- 哪种修复类型最频繁
- 发现模型回归

## 重试策略

- 最大重试：3次（指数退避：1s → 2s → 4s）
- 只重试特定错误类型：工具输入错误、超时
- 非幂等任务失败后，先检查副作用再决定重试

## 上下文管理

context-monitor.sh 基于轮次计数估算使用率并打印警告（hook 无法自动执行 /compact）：
- >70%：打印警告，建议手动 `/compact`
- >80%：打印强烈警告，建议保存状态并重启

## 规则

- repair where you can
- extend semantics where you can't
- surface the choice either way
- 修复后重新验证，不直接放行
