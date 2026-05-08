# Claude Harness Pro — 优化迭代路线图

## 迭代原则

> "the harness is where you mediate between distributions"

每次迭代必须有**数据驱动**：先看 telemetry 数据，再决定优化方向。

---

## Phase 1: 基础加固（第1-2周）— 已完成第一轮优化

### 1.0 上下文优化（2026-05-06 已完成）

**问题：** 33 个文件、2560 行代码可能导致上下文爆炸和 token 浪费。

**优化动作：**
- [x] 合并 `SKILL.md` + `USAGE.md` → 统一入口文档（消除重复，减少模型"不知道该读哪份"的困惑）
- [x] 将 `ROADMAP.md` + `POSTMORTEM.md` 移入 `docs/`（明确标记为"不自动加载"的参考文档）
- [x] 重写 5 个 Skills，**移除对外部脚本文件名的直接引用**（如 `lib/dag-engine.sh` → "执行拓扑排序"），阻止模型"探索系统"时的连锁读取
- [x] 删除 3 个 Agents 定义文件（`planner.md` / `generator.md` / `evaluator.md`），将其核心约束内联到对应 Skill
- [x] 更新 `install.sh` 去掉 agents 目录处理

**效果：**
- 文件数：34 → 31（删除 4 个 + 新增 1 个 `CONTEXT_ANALYSIS.md`）
- 运行时上下文：~1300 tokens → ~700 tokens（估算降低 40%）
- 常驻上下文：~500 tokens → ~300 tokens

**详细分析：** 见 `CONTEXT_ANALYSIS.md`

### 1.1 修复已知脆弱点（2026-05-08 已完成，五轮修复）

> 详见 `FIX_REPORT.md` — 第一轮 18 项（P0×4, P1×6, P2×8）+ 第二轮 3 个根因级 P0 + 第三轮 6 项闭环审计 + 第四轮 1 项文档措辞修正 + 第五轮 1 项恢复链路描述对齐。

**Schema验证降级问题** ✅
- `lib/schema-validator.sh` 已改为纯 Python 标准库实现，不依赖 pyyaml/jsonschema
- 支持递归嵌套校验、pattern 正则、minimum/maximum、数组 items

**幂等性精度问题** ✅
- `lib/idempotency.sh` 已有 `compute_hash` 函数，跨平台兼容 md5sum/md5/降级

**Context Reset自动化** ✅
- 引入轮次计数文件 `.claude/evidence/.round-count`，`context-monitor.sh` 基于计数估算使用率
- `session-start.sh` 每次启动递增计数

**heredoc stdin 冲突修复** ✅（第二轮根因修复）
- tool-repair.sh / relational-repair.sh / feedback-formatter.sh 的 `echo | python3 << heredoc` 写法导致 stdin 丢失
- 改用 `export _INPUT=$(cat)` + `os.environ.get()` 绕开冲突

**其他修复：**
- hooks/ 改为薄壳委托 lib/，消除代码重复
- settings.json 移除无效 permissions 块
- post-tool-use schema gate 按 schema 类型分发到正确数据文件
- 所有 .sh 文件添加可执行权限
- relational-repair 工具名对齐 Claude Code（Read/Edit）
- 新建 .gitignore
- 清理文档漂移（删除 settings.local.json、更新过期引用）
- harness-review SKILL 标注已实现 vs 占位能力
- 文档全面更新

**第三轮闭环修复：**
- install.sh 空环境首次安装不再报错（mkdir -p 创建 gitignore 父目录）
- check-stop.sh 能正确持久化 session_end（模板含字段 + hook 支持插入缺失字段）
- 默认安装后 schema gate 真正落地（新建 project.schema.yaml）
- schema-validator.sh 支持 number/float 类型
- 所有文档的上下文管理描述对齐实际实现（打印警告，非自动操作）
- 移除未接线的 test_coverage_min，删除残留的 settings.local.json

### 1.2 完善文档

- 为每个Skill写更详细的触发示例
- 补充 troubleshooting 章节
- 写一份 "从0到自主运行" 的完整教程

### 1.3 实际使用测试

在真实项目中使用至少3天，记录：
- 每天触发多少次 Tool Repair？
- 哪种类型的repair最频繁？
- 哪些任务失败了3次重试？
- Context Reset触发了几次？

---

## Phase 2: 数据驱动优化（第2-6周）

> 基于 Rahul Garg（Fowler 网站）的 Feedback Flywheel 理念：观察失败 → 诊断根因 → 系统性修复 → 验证改善 → 迭代。

**每周循环：**
1. 运行 `bash .claude/lib/telemetry.sh report` → 收集数据（telemetry 已内置 suggestion）
2. 识别高频错误模式 → 诊断根因
3. 系统性修复（更新 schema / repair 规则 / Skill 约束）→ 不是一次性补丁
4. 验证改善 → 下周数据对比

---

### 2.1 扩展 Tool Repair 规则

根据 telemetry 数据，发现新错误模式后添加repair：

```bash
# 查看最常见的失败
bash .claude/lib/telemetry.sh report

# 如果发现新的高频错误模式
# 1. 在 lib/tool-repair.sh 中添加新repair函数
# 2. 确保修复顺序正确
# 3. 更新测试用例
```

**预期新增repair**（根据经验）：
- 数字字符串化：`"42"` → `42`
- 布尔字符串化：`"true"` → `true`
- 多余嵌套：`{"data": {"value": x}}` → `{"value": x}`
- 字段名大小写：`FilePath` vs `filePath`

### 2.2 完善 Relational Repair

为更多工具添加默认值策略：

| 工具 | 常见relational缺失 | 默认策略 |
|------|-------------------|---------|
| WriteFile | 缺少encoding | default: utf-8 |
| Bash | 缺少cwd | default: 项目根目录 |
| Glob | 缺少pattern | 报错（无法猜测） |
| Grep | 缺少path | default: 项目根目录 |

### 2.3 自适应重试策略

当前：固定3次重试，指数退避。

优化：根据历史成功率动态调整。

```json
// project.json 中新增
"adaptive_retry": {
  "base_retries": 3,
  "high_failure_tools": ["ReadFile"],
  "high_failure_extra_retries": 2
}
```

实现：telemetry 数据中某个工具的修复率>30%时，自动增加该工具的重试次数。

### 2.4 多模型支持

不同模型有不同的tool calling特性：

| 模型 | 常见错误模式 |
|------|-----------|
| Claude | 较少错误，偶尔schema drift |
| DeepSeek | 4种shape错误 + autolink |
| Qwen | 类似DeepSeek |
| GLM | 类似DeepSeek |

优化：在 `project.json` 中指定模型，加载对应的repair优先级：

```json
"model_profile": {
  "name": "deepseek-v4",
  "repair_priority": ["null_removal", "string_array_parse", "autolink_unwrap"]
}
```

---

## Phase 3: 中期演进（第2-4个月）

### 3.1 自学习Harness

根据历史数据自动优化：

```
每周运行一次分析：
1. 读取 telemetry 数据
2. 发现高频错误模式
3. 自动生成新的repair规则草案
4. 人工审核后合并
```

实现：`lib/learning.sh` — 分析telemetry，输出建议：
```
📊 Weekly Analysis
High failure rate on tool "WriteFile": 35%
Most common issue: autolink in path (18 occurrences)
Suggestion: Increase autolink repair priority
```

### 3.2 更智能的DAG调度

当前：静态拓扑排序，执行前确定批次。

优化：动态调度，运行时根据资源调整：
- 如果某个task-2的依赖task-1提前完成 → 立即开始task-2
- 如果检测到内存压力 → 降低并行度
- 如果某个任务持续失败 → 标记为blocked，尝试无依赖的后续任务

### 3.3 与外部工具集成

- **GitHub Actions**: 把harness作为CI步骤运行
- **Slack/钉钉**: 任务完成或失败时推送通知
- **日志系统**: 把telemetry发送到外部监控（如Datadog）

### 3.4 更完善的Eval体系

当前：三层评估（Rule→Tool→LLM）

增加：
- **基准测试**：每个任务完成后记录执行时间、token消耗、重试次数
- **回归检测**：对比历史数据，发现性能退化
- **A/B测试**：测试不同repair策略的效果

---

## Phase 4: 长期愿景（第4-12个月）

### 4.1 多Agent协作

当前：单个Claude实例完成所有工作。

愿景：多个Agent并行协作：
- Planner Agent 规划
- Generator Agent A 实现后端
- Generator Agent B 实现前端
- Evaluator Agent 独立审查
- 通过state.md和 Plans.md 协调

### 4.2 Harness as a Service

把harness部署为独立服务：
- 接收GitHub webhook（PR创建、Issue分配）
- 自动启动Agent处理
- 完成后自动提交PR
- 人类只负责最终review和合并

### 4.3 跨项目知识迁移

- 收集多个项目的telemetry数据
- 发现跨项目的通用错误模式
- 生成"通用repair规则库"
- 新项目自动继承已验证的规则

### 4.4 模型自适应契约

终极愿景：harness自动学习每个模型的弱点，动态调整契约：

```
使用Claude时：严格schema（它很少出错）
使用DeepSeek时：宽容schema + 更多repair（它需要更多帮助）
使用新模型时：先观察100次调用，再确定最优契约
```

---

## 迭代检查清单

每次发布新版本前检查：

- [ ] telemetry数据是否显示错误率下降？
- [ ] 新增repair是否有对应的测试用例？
- [ ] 文档是否更新了新的使用方法？
- [ ] 是否向后兼容（旧项目能平滑升级）？
- [ ] 性能是否有退化（启动时间、hook延迟）？

---

## 如何开始第一次迭代

### 本周就做的事

1. **使用3天**：在真实项目中使用harness，记录问题
2. **查看telemetry**：`bash .claude/lib/telemetry.sh report`
3. **修复最痛的点**：根据数据决定先修什么

### 一个具体的例子

假设使用3天后发现：
```
📊 Tool Repair Telemetry
By repair type:
  parsed_string_array: 45    ← 最频繁
  removed_null: 23
  unwrapped_autolink: 8
```

迭代动作：
1. 在 `lib/tool-repair.sh` 中增强 `parsed_string_array` 修复（覆盖更多边界情况）
2. 在 `lib/telemetry.sh` 中添加 `parsed_string_array` 的细分统计（哪些工具最常触发）
3. 更新文档，告知用户 "如果频繁看到string_array修复，考虑在schema中放宽该字段的类型"
4. 测试修复后，观察下一周的telemetry是否显示该错误减少

---

## 关键指标（KPIs）

追踪这些指标来衡量迭代效果：

| 指标 | 当前目标 | 优化方向 |
|------|---------|---------|
| Tool Repair 率 | <20% | 降低 = 契约设计更好 |
| 任务成功率（0-3次重试内完成） | >90% | 提高 |
| 平均重试次数 | <0.5 | 降低 |
| Context Reset 频率 | <1次/天 | 降低（通过更好的compact） |
| 人类干预次数 | <2次/天 | 降低（更自主） |
| 安装到自主运行的时间 | <10分钟 | 降低 |

---

> "The most successful builders of the next decade won't be the ones who write the best code. They'll be the ones who engineer the best harnesses."

持续迭代的核心：**数据驱动 + 小步快跑 + 保持简单**。
