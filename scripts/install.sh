#!/usr/bin/env bash
#
# 构建并安装到 /Applications。
#
#   ./scripts/install.sh            # Universal 构建后安装
#   ./scripts/install.sh --native   # 只构建当前架构，更快
#
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

TARGET="/Applications/simDrop.app"

echo "==> 构建"
"$ROOT/scripts/build.sh" "$@"

if [[ ! -d "$ROOT/dist/simDrop.app" ]]; then
  echo "!! 构建产物不存在：dist/simDrop.app" >&2
  exit 1
fi

echo "==> 停止正在运行的实例"
if pgrep -f "simDrop.app/Contents/MacOS/simDrop" >/dev/null 2>&1; then
  osascript -e 'tell application "simDrop" to quit' >/dev/null 2>&1 || \
    pkill -f "simDrop.app/Contents/MacOS/simDrop" || true
  sleep 1
fi

echo "==> 安装到 $TARGET"
rm -rf "$TARGET"
cp -R "$ROOT/dist/simDrop.app" "$TARGET"

# 自己构建的包不会被 Gatekeeper 打隔离标记，但保险起见清一次。
xattr -dr com.apple.quarantine "$TARGET" 2>/dev/null || true

echo "==> 启动"
open "$TARGET"

echo ""
echo "已安装：$TARGET"
echo "菜单栏会出现托盘图标；直接拖动文件即可看到浮窗。"
