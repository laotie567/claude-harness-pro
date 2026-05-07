#!/bin/bash
# DAG引擎 — 解析Plans.md中的DAG，计算执行顺序
# 用法: bash dag-engine.sh [项目目录] [--dry-run]

PROJECT_DIR="${1:-$(pwd)}"
PLANS="$PROJECT_DIR/Plans.md"
DRY="${2:-}"

if [ ! -f "$PLANS" ]; then
  echo "Plans.md not found"
  exit 1
fi

export _DAG_PLANS="$PLANS"
export _DAG_DRY="$DRY"
export _DAG_PROJECT="$PROJECT_DIR"

python3 << 'PYEOF'
import re, sys, os

PLANS = os.environ['_DAG_PLANS']
DRY = os.environ['_DAG_DRY']
PROJECT_DIR = os.environ['_DAG_PROJECT']

with open(PLANS) as f:
    text = f.read()

# 解析DAG
tasks = []
dag_block = re.search(r'## DAG\s*```(.*?)```', text, re.DOTALL)
if dag_block:
    for line in dag_block.group(1).strip().split('\n'):
        line = line.strip()
        if not line or line.startswith('#'):
            continue
        # 容错解析：允许灵活的空白和可选的 verify 字段
        m = re.match(r'(task-\d+)\s*\[(.*?)\]\s*\[depends:\s*(.*?)\](?:\s*\[verify:\s*(.*?)\])?', line)
        if m:
            tasks.append({
                'id': m.group(1),
                'name': m.group(2).strip(),
                'depends': [d.strip() for d in m.group(3).split(',') if d.strip() and d.strip().lower() != 'none'],
                'verify': m.group(4).strip() if m.group(4) else 'manual'
            })
        else:
            # 无法解析的行，给出警告但不中断
            print(f"  ⚠️  跳过无法解析的行: {line[:60]}")

if not tasks:
    print("⚠️  No valid DAG tasks found in Plans.md")
    print("   期望格式: task-N [名称] [depends: task-X, task-Y] [verify: 标准]")
    print("   示例: task-1 [用户登录] [depends: none] [verify: 测试通过]")
    print("   注意: 每个字段必须用方括号 [] 包裹，depends 中多个任务用逗号分隔")
    sys.exit(0)

# 拓扑排序
deps = {t['id']: set(t['depends']) for t in tasks}
indegree = {t['id']: len(deps[t['id']]) for t in tasks}
queue = [t['id'] for t in tasks if indegree[t['id']] == 0]
batches = []

while queue:
    batch = queue[:]
    queue = []
    batches.append(batch)
    for tid in batch:
        for t in tasks:
            if tid in deps[t['id']]:
                indegree[t['id']] -= 1
                if indegree[t['id']] == 0:
                    queue.append(t['id'])

all_ids = {t['id'] for t in tasks}
done = set()
for b in batches:
    done.update(b)

if done != all_ids:
    print(f"🚫 循环依赖: {all_ids - done}")
    sys.exit(1)

print(f"📊 DAG: {len(tasks)} tasks, {len(batches)} batches")
for i, batch in enumerate(batches, 1):
    print(f"  Batch {i}: {', '.join(batch)}")

if DRY != '--dry-run':
    # 写入state.md
    state_file = os.path.join(PROJECT_DIR, '.claude', 'state.md')
    try:
        with open(state_file) as f:
            state = f.read()
        backticks = '```'
        dag_yaml = '\n'.join([f"  - {t['id']}: [{', '.join(t['depends'])}] -> {t['verify']}" for t in tasks])
        if '## DAG' in state:
            state = re.sub(r'## DAG.*?(?=\n## |\Z)', f'## DAG\n{backticks}\n{dag_yaml}\n{backticks}\n', state, flags=re.DOTALL)
        with open(state_file, 'w') as f:
            f.write(state)
        print(f"✅ DAG written to state.md")
    except Exception as e:
        print(f"State update error: {e}")
PYEOF
