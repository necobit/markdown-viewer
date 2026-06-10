#!/usr/bin/env bash
# 黄色背景に ".md" のアプリアイコン（AppIcon.icns）を生成する。
set -euo pipefail
cd "$(dirname "$0")"

ICONSET="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$ICONSET"
mkdir -p Resources

gen() { # gen <size> <filename>
  swift scripts/make-icon.swift "$ICONSET/$2" "$1"
}

echo "==> PNG 各サイズを生成"
gen 16   icon_16x16.png
gen 32   icon_16x16@2x.png
gen 32   icon_32x32.png
gen 64   icon_32x32@2x.png
gen 128  icon_128x128.png
gen 256  icon_128x128@2x.png
gen 256  icon_256x256.png
gen 512  icon_256x256@2x.png
gen 512  icon_512x512.png
gen 1024 icon_512x512@2x.png

echo "==> icns へ変換"
# iconutil の -o は相対パスだと失敗することがあるため絶対パスを渡す。
iconutil -c icns "$ICONSET" -o "$PWD/Resources/AppIcon.icns"

echo "完了: Resources/AppIcon.icns"
ls -la Resources/AppIcon.icns
