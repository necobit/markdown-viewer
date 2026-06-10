#!/usr/bin/env bash
# .md / Markdown を MarkdownViewer.app で開くデフォルトに設定する。
# duti が必要（Homebrew: brew install duti）。
set -euo pipefail
cd "$(dirname "$0")"

BUNDLE_ID="com.necobit.MarkdownViewer"
APP="$PWD/MarkdownViewer.app"

if [ ! -d "$APP" ]; then
  echo "MarkdownViewer.app がありません。先に ./build.sh を実行してください。" >&2
  exit 1
fi

# 念のため再登録。
"/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister" -f "$APP" || true

if command -v duti >/dev/null 2>&1; then
  echo "==> duti でデフォルト設定"
  duti -s "$BUNDLE_ID" net.daringfireball.markdown all || true
  for ext in md markdown mdown mkd mkdn markdn mdwn; do
    duti -s "$BUNDLE_ID" ".$ext" all || true
  done
  echo "完了。Finder で .md をダブルクリックして確認してください。"
else
  cat <<'EOF'
duti が見つかりませんでした。

方法 A（推奨）: duti をインストールして再実行
  brew install duti
  ./set-default-app.sh

方法 B（手動）: Finder で設定
  1. 任意の .md ファイルを選択し ⌘I（情報を見る）
  2. 「このアプリケーションで開く」で MarkdownViewer を選択
  3. 「すべてを変更…」をクリック
EOF
fi
