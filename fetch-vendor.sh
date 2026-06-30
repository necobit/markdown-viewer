#!/usr/bin/env bash
# vendor JS/CSS をオフライン同梱用に取得する。
# 取得物は Resources/vendor/ 配下に置かれ、ビルド時に .app へバンドルされる。
set -euo pipefail
cd "$(dirname "$0")"

# marked は JavaScriptCore 上で文書サイズに対し O(n²)（583KB の md で 19 秒）のため
# markdown-it を使う（同じ入力が 63ms）。
V_MARKDOWNIT="14.1.0"
V_MERMAID="11.4.1"
V_HLJS="11.10.0"
V_GHCSS="5.8.1"

DEST="Resources/vendor"
mkdir -p "$DEST"

echo "markdown-it@${V_MARKDOWNIT}"
curl -fsSL "https://cdn.jsdelivr.net/npm/markdown-it@${V_MARKDOWNIT}/dist/markdown-it.min.js" -o "$DEST/markdown-it.min.js"
echo "mermaid@${V_MERMAID}"
curl -fsSL "https://cdn.jsdelivr.net/npm/mermaid@${V_MERMAID}/dist/mermaid.min.js" -o "$DEST/mermaid.min.js"
echo "highlight.js@${V_HLJS}"
curl -fsSL "https://cdn.jsdelivr.net/npm/@highlightjs/cdn-assets@${V_HLJS}/highlight.min.js" -o "$DEST/highlight.min.js"
echo "github-markdown-css@${V_GHCSS}"
curl -fsSL "https://cdn.jsdelivr.net/npm/github-markdown-css@${V_GHCSS}/github-markdown.css" -o "$DEST/github-markdown.css"
echo "highlight.js github theme (light/dark)"
curl -fsSL "https://cdn.jsdelivr.net/npm/@highlightjs/cdn-assets@${V_HLJS}/styles/github.min.css" -o "$DEST/highlight-github.css"
curl -fsSL "https://cdn.jsdelivr.net/npm/@highlightjs/cdn-assets@${V_HLJS}/styles/github-dark.min.css" -o "$DEST/highlight-github-dark.css"

echo "done -> $DEST"
ls -la "$DEST"
