#!/usr/bin/env bash
#
# 构建 simDrop.app
#
# 默认产出 Universal 二进制（arm64 + x86_64），在 Apple Silicon 与 Intel Mac 上
# 都能原生运行。只想要当前架构时加 --native。
#
# 用法：
#   ./scripts/build.sh            # Universal，输出到 dist/simDrop.app
#   ./scripts/build.sh --native   # 仅当前架构（更快）
#   ./scripts/build.sh --dmg      # 额外打一个 dmg
#
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

APP_NAME="simDrop"
DIST="$ROOT/dist"
APP="$DIST/$APP_NAME.app"
CONFIG="release"

NATIVE=0
MAKE_DMG=0
for arg in "$@"; do
  case "$arg" in
    --native) NATIVE=1 ;;
    --dmg) MAKE_DMG=1 ;;
    *) echo "未知参数: $arg" >&2; exit 1 ;;
  esac
done

echo "==> 清理旧产物"
rm -rf "$APP"
mkdir -p "$DIST"

if [[ $NATIVE -eq 1 ]]; then
  echo "==> 编译（当前架构，${CONFIG}）"
  swift build -c "$CONFIG" --disable-sandbox
  BIN="$(swift build -c "$CONFIG" --disable-sandbox --show-bin-path)/$APP_NAME"
else
  echo "==> 编译 arm64 + x86_64（${CONFIG}）"
  swift build -c "$CONFIG" --disable-sandbox --arch arm64
  ARM_BIN="$(swift build -c "$CONFIG" --disable-sandbox --arch arm64 --show-bin-path)/$APP_NAME"
  swift build -c "$CONFIG" --disable-sandbox --arch x86_64
  X86_BIN="$(swift build -c "$CONFIG" --disable-sandbox --arch x86_64 --show-bin-path)/$APP_NAME"

  if [[ ! -f "$ARM_BIN" || ! -f "$X86_BIN" ]]; then
    echo "!! 找不到单架构产物，回退为当前架构构建" >&2
    swift build -c "$CONFIG" --disable-sandbox
    BIN="$(swift build -c "$CONFIG" --disable-sandbox --show-bin-path)/$APP_NAME"
  else
    echo "==> 合并为 Universal"
    mkdir -p "$DIST/.merge"
    lipo -create "$ARM_BIN" "$X86_BIN" -output "$DIST/.merge/$APP_NAME"
    BIN="$DIST/.merge/$APP_NAME"
  fi
fi

if [[ ! -f "$BIN" ]]; then
  echo "!! 构建失败：找不到可执行文件 $BIN" >&2
  exit 1
fi

echo "==> 组装 $APP_NAME.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$APP_NAME"
chmod +x "$APP/Contents/MacOS/$APP_NAME"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

if [[ -f "$ROOT/Resources/AppIcon.icns" ]]; then
  cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
  /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$APP/Contents/Info.plist" 2>/dev/null || true
fi

echo "==> 签名（ad-hoc）"
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || echo "   (ad-hoc 签名跳过)"

echo "==> 校验"
lipo -info "$APP/Contents/MacOS/$APP_NAME" || true
codesign -dv "$APP" 2>&1 | grep -E "Identifier|Signature" || true

if [[ $MAKE_DMG -eq 1 ]]; then
  echo "==> 打包 dmg"
  DMG="$DIST/$APP_NAME.dmg"
  rm -f "$DMG"
  STAGE="$DIST/.dmg-stage"
  rm -rf "$STAGE"; mkdir -p "$STAGE"
  cp -R "$APP" "$STAGE/"
  ln -s /Applications "$STAGE/Applications"
  hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
  rm -rf "$STAGE"
  echo "   $DMG"
fi

rm -rf "$DIST/.merge"
echo ""
echo "完成：$APP"
echo "运行：open \"$APP\""
