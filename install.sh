#!/bin/bash
set -e
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODE="${1:-help}"

case "$MODE" in
  --global)
    echo "=== Claude Harness Pro — 全局安装 ==="
    mkdir -p "$HOME/.claude"/{skills,hooks,schemas,lib}
    for s in harness-core harness-plan harness-review harness-onboard harness-recovery; do
      mkdir -p "$HOME/.claude/skills/$s"
      cp "$SCRIPT_DIR/.claude/skills/$s/SKILL.md" "$HOME/.claude/skills/$s/"
      echo "[✓] Skill: $s"
    done
    cp "$SCRIPT_DIR/.claude/hooks/"*.sh "$HOME/.claude/hooks/"
    chmod +x "$HOME/.claude/hooks/"*.sh
    cp "$SCRIPT_DIR/.claude/schemas/"*.yaml "$HOME/.claude/schemas/"
    cp "$SCRIPT_DIR/.claude/lib/"*.sh "$HOME/.claude/lib/"
    chmod +x "$HOME/.claude/lib/"*.sh
    echo "[✓] Hooks + Schemas + Lib"
    echo "全局安装完成"
    ;;

  --project)
    TARGET="$(pwd)"
    echo "=== 项目初始化 ==="
    mkdir -p "$TARGET/.claude"/{hooks,schemas,lib,evidence/{idempotency,metrics}}
    cp "$SCRIPT_DIR/project/"*.md "$TARGET/" 2>/dev/null || true
    cp "$SCRIPT_DIR/project/project.json" "$TARGET/" 2>/dev/null || true
    cp "$SCRIPT_DIR/.claude/settings.json" "$TARGET/.claude/"
    cp "$SCRIPT_DIR/.claude/hooks/"*.sh "$TARGET/.claude/hooks/"
    chmod +x "$TARGET/.claude/hooks/"*.sh
    cp "$SCRIPT_DIR/.claude/schemas/"*.yaml "$TARGET/.claude/schemas/"
    cp "$SCRIPT_DIR/.claude/lib/"*.sh "$TARGET/.claude/lib/"
    chmod +x "$TARGET/.claude/lib/"*.sh
    if [ ! -f "$TARGET/.claude/state.md" ]; then
      cat > "$TARGET/.claude/state.md" << 'EOF'
# State

## Meta
- version: 1.0
- session:
- started:
- model:
- session_end:

## Current
- task:
- status: pending
- progress: 0%
- retries: 0
- updated:

## DAG
```
```

## Log
EOF
    fi
    mkdir -p "${HOME}/.config/git"
    grep -q "\.claude/state\.md" "${HOME}/.config/git/ignore" 2>/dev/null || echo "**/.claude/state.md" >> "${HOME}/.config/git/ignore"
    echo "完成。编辑 project.json，然后运行 'claude'。"
    ;;

  *)
    echo "Claude Harness Pro"
    echo "bash install.sh --global    # 一次"
    echo "bash install.sh --project   # 每个项目"
    ;;
esac
