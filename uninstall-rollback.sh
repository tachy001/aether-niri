#!/usr/bin/env bash
# uninstall-rollback.sh — 从最近一次（或指定的）备份目录无损还原配置
set -euo pipefail

BACKUP_DIR="${1:-}"
if [ -z "$BACKUP_DIR" ]; then
    if [ -f "$HOME/.last-aether-niri-backup" ]; then
        BACKUP_DIR="$(cat "$HOME/.last-aether-niri-backup")"
    else
        echo "错误: 未找到 ~/.last-aether-niri-backup，请手动传入备份目录路径。" >&2
        exit 1
    fi
fi

if [ ! -d "$BACKUP_DIR" ]; then
    echo "错误: 备份目录不存在: $BACKUP_DIR" >&2
    exit 1
fi

echo ">>> 正在从备份还原: $BACKUP_DIR"
if [ -d "$BACKUP_DIR/config" ]; then
    cp -a "$BACKUP_DIR/config/." "$HOME/.config/"
fi
if [ -d "$BACKUP_DIR/local-bin" ]; then
    mkdir -p "$HOME/.local/bin"
    cp -a "$BACKUP_DIR/local-bin/." "$HOME/.local/bin/"
fi

if command -v niri >/dev/null 2>&1 && [ -f "$HOME/.config/niri/config.kdl" ]; then
    niri validate -c "$HOME/.config/niri/config.kdl" || true
fi

echo "[DONE] 已完成配置回滚。建议注销重登 Niri 会话。"
