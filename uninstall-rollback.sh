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

# 1. 删除安装前不存在、安装时新建的文件或目录（逆序删除，确保子路径先于父目录）
if [ -f "$BACKUP_DIR/created-paths.txt" ]; then
    mapfile -t created < "$BACKUP_DIR/created-paths.txt"
    for (( idx=${#created[@]}-1; idx>=0; idx-- )); do
        rel="${created[$idx]%$'\r'}"
        [ -n "$rel" ] || continue
        target="$HOME/$rel"
        if [ -e "$target" ] || [ -L "$target" ]; then
            rm -rf "$target"
        fi
    done
fi

# 2. 精确还原安装前已存在并被备份的文件/目录（先删再拷，避免残留新增文件）
if [ -f "$BACKUP_DIR/backed-up-paths.txt" ] && [ -d "$BACKUP_DIR/files" ]; then
    while IFS= read -r rel; do
        rel="${rel%$'\r'}"
        [ -n "$rel" ] || continue
        src="$BACKUP_DIR/files/$rel"
        dst="$HOME/$rel"
        if [ -e "$src" ] || [ -L "$src" ]; then
            rm -rf "$dst"
            mkdir -p "$(dirname "$dst")"
            cp -a "$src" "$dst"
        fi
    done < "$BACKUP_DIR/backed-up-paths.txt"
elif [ -d "$BACKUP_DIR/files" ]; then
    cp -a "$BACKUP_DIR/files/." "$HOME/"
fi

# 兼容旧版备份布局（config/ 与 local-bin/）
if [ -d "$BACKUP_DIR/config" ]; then
    cp -a "$BACKUP_DIR/config/." "$HOME/.config/"
fi
if [ -d "$BACKUP_DIR/local-bin" ]; then
    mkdir -p "$HOME/.local/bin"
    cp -a "$BACKUP_DIR/local-bin/." "$HOME/.local/bin/"
fi

# 3. 精确恢复 --clean-conflicts 停用的旧服务原始状态（enabled / active）
if [ -f "$BACKUP_DIR/disabled-services.txt" ] && command -v systemctl >/dev/null 2>&1; then
    while IFS= read -r line; do
        line="${line%$'\r'}"
        [ -n "$line" ] || continue
        read -r svc was_enabled was_active <<< "$line"
        [ -n "$svc" ] || continue
        if [ -z "${was_enabled:-}" ] || [ -z "${was_active:-}" ]; then
            systemctl --user enable --now "$svc" 2>/dev/null || true
        elif [ "$was_enabled" = "1" ] && [ "$was_active" = "1" ]; then
            systemctl --user enable --now "$svc" 2>/dev/null || true
        elif [ "$was_enabled" = "1" ]; then
            systemctl --user enable "$svc" 2>/dev/null || true
        elif [ "$was_active" = "1" ]; then
            systemctl --user start "$svc" 2>/dev/null || true
        fi
    done < "$BACKUP_DIR/disabled-services.txt"
fi

# 4. 提示已安装的伴生程序（避免在无 root 权限的回滚中静默失败）
if [ -s "$BACKUP_DIR/installed-companions.txt" ]; then
    echo "[NOTE] 安装时曾写入以下系统伴生程序，如需彻底移除请手动执行："
    while IFS= read -r comp; do
        comp="${comp%$'\r'}"
        [ -n "$comp" ] && echo "       sudo rm -f /usr/local/bin/$comp /usr/bin/$comp"
    done < "$BACKUP_DIR/installed-companions.txt"
fi

if command -v niri >/dev/null 2>&1 && [ -f "$HOME/.config/niri/config.kdl" ]; then
    niri validate -c "$HOME/.config/niri/config.kdl" || true
fi

echo "[DONE] 已完成配置回滚。建议注销重登 Niri 会话。"
