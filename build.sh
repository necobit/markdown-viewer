#!/usr/bin/env bash
# MarkdownViewer.app をビルドして組み立て、LaunchServices に登録する。
# Xcode プロジェクトは使わず swiftc でコンパイルし、.app バンドルを手動で組む。
set -euo pipefail
cd "$(dirname "$0")"

APP="MarkdownViewer.app"
BIN="MarkdownViewer"

# vendor が無ければ取得を促す。
if [ ! -f "Resources/vendor/mermaid.min.js" ]; then
  echo "vendor が見つかりません。先に ./fetch-vendor.sh を実行してください。" >&2
  exit 1
fi

echo "==> クリーン"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
mkdir -p "$APP/Contents/Resources"

echo "==> Swift コンパイル"
swiftc -O \
  -framework AppKit -framework WebKit \
  -o "$APP/Contents/MacOS/$BIN" \
  Sources/*.swift

echo "==> リソース配置"
cp Info.plist "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
cp -R Resources/vendor "$APP/Contents/Resources/vendor"
if [ -f "Resources/AppIcon.icns" ]; then
  cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
fi

echo "==> アドホック署名"
codesign --force --deep --sign - "$APP"

echo "==> LaunchServices 登録"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [ -x "$LSREGISTER" ]; then
  "$LSREGISTER" -f "$PWD/$APP"
fi

echo "完了: $PWD/$APP"
echo "起動テスト例: open -a \"$PWD/$APP\" sample.md"
