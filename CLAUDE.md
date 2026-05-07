# 项目约定

## 项目信息（请填写）
- **名称**: 
- **技术栈**: 
- **测试命令**: 
- **构建命令**: 
- **代码风格**: 

## 全局规则
- 所有代码必须有测试
- 不硬编码 secrets
- 输入必须在服务端验证
- 状态信息必须写入 .claude/state.md

## 上下文管理
- 超过 15 轮时主动 /compact
- context-monitor.sh 打印上下文估算警告时，手动执行 /compact 或重启会话

## 角色（由对应 Skill 承担）
- **规划** (harness-plan): 分析需求，拆成DAG，写入 Plans.md
- **实现** (harness-core): 执行任务，跑测试，客观报告结果
- **审查** (harness-review): 三层评估（Schema→编译/测试→审查）
