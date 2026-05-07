#!/bin/bash
# 客观反馈格式化器 — 去除情绪化语言
# 用法: cat error.log | bash feedback-formatter.sh

export _FF_INPUT=$(cat)

echo ""
echo "═══════════════════════════════════════"
echo "  Objective Feedback"
echo "═══════════════════════════════════════"
echo ""

python3 << 'PYEOF'
import re, sys, os
text = os.environ.get('_FF_INPUT', '')

# 去除情绪化语言
emotional = [
    r'(?i)you are stupid', r'(?i)this is completely wrong',
    r'(?i)terrible', r'(?i)horrible', r'(?i)awful',
    r'(?i)you failed', r'(?i)disappointing'
]
for p in emotional:
    text = re.sub(p, '[REDACTED]', text)

# 提取关键错误
errors = []
if 'error TS' in text or 'SyntaxError' in text:
    errors += re.findall(r'(error TS[0-9]+.*?)(?=\n|$)', text, re.DOTALL)[:3]
if 'Traceback' in text:
    lines = text.strip().split('\n')
    for l in reversed(lines):
        if l.strip() and not l.startswith('  File'):
            errors.append(l)
            break
if 'FAIL' in text or 'AssertionError' in text:
    errors += re.findall(r'(FAIL:.*?|AssertionError:.*?)\n', text)[:3]
if 'Schema validation failed' in text:
    errors += re.findall(r'(Schema validation.*?|does not match.*?)\n', text)[:2]

if not errors:
    errors = [text[:500]]

print("=== Specific Issues ===")
for i, e in enumerate(errors, 1):
    print(f"\n[{i}] {e.strip()}")

print("\n=== Required Actions ===")
print("Please resolve the above specific errors and re-run verification.")
PYEOF

echo ""
echo "═══════════════════════════════════════"
echo ""
