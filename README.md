# Markdown Viewer (macOS)

Finder で `.md` ファイルをダブルクリックすると、整形された Markdown を表示するネイティブ macOS アプリ。**Mermaid 図**・**画像**・**コードハイライト**・**ダークモード**・**保存時の自動リロード**に対応。

- ネイティブ Swift (AppKit) + WKWebView 製。軽量・高速起動。
- 描画は `markdown-it`（Markdown→HTML）と `mermaid.js`（図）。JS/CSS はアプリ内に同梱し**完全オフライン**で動作。
- GitHub 風スタイル（`github-markdown-css` + `highlight.js`）。

## インストール

### A. ビルド済みアプリを使う（かんたん・推奨）

1. [Releases](../../releases) から `MarkdownViewer.app.zip` をダウンロード
2. 解凍して `MarkdownViewer.app` を「アプリケーション」フォルダへドラッグ
3. 初回のみ **右クリック →「開く」**（アドホック署名のため Gatekeeper の警告が出ます。一度許可すれば以後はダブルクリックで開けます）

> 依存ライブラリ（markdown-it / mermaid / highlight.js / CSS）はアプリ内に同梱され、**ネットワーク通信なし**で動作します。

### B. ソースからビルドする

依存ライブラリはリポジトリに同梱済みのため、`./build.sh` だけでビルドできます（`swiftc` / Xcode Command Line Tools が必要）。

```bash
# ビルド（MarkdownViewer.app を生成・LaunchServices に登録）
./build.sh

# .md のデフォルトアプリに設定（任意。duti 推奨）
./set-default-app.sh
```

> 同梱ライブラリを更新したい場合のみ `./fetch-vendor.sh`（ネット接続が必要）を実行してください。

## 使い方

- Finder で `.md` をダブルクリック（デフォルト設定後）。
- もしくはターミナルから:
  ```bash
  open -a "$PWD/MarkdownViewer.app" sample/sample.md
  ```
- メニュー:
  - `File > Open…` (⌘O) — ファイルを開く
  - `File > Reload` (⌘R) — 再読み込み
  - `View > Zoom In/Out/Actual Size` (⌘+ / ⌘- / ⌘0) — 拡大縮小

## 機能詳細

| 機能 | 説明 |
|------|------|
| Mermaid | ` ```mermaid ` コードブロックを図として描画 |
| 画像 | 相対パス画像をカスタムスキーム経由で表示 |
| コードハイライト | highlight.js による言語別ハイライト |
| ダークモード | システム外観に追従（Mermaid テーマも切替） |
| 自動リロード | ファイル保存を検知して再描画（スクロール位置保持） |

## 構成

```
build.sh             ビルド＆.app組み立て＆LaunchServices登録
fetch-vendor.sh      JS/CSS ライブラリ取得
set-default-app.sh   .md のデフォルトアプリ設定
Info.plist           ドキュメントタイプ（.md）宣言
Sources/             Swift ソース
Resources/vendor/    同梱する markdown-it / mermaid / highlight.js / CSS
sample/              動作確認用サンプル
```

## デフォルトアプリ設定（手動の場合）

`duti` が無い場合は Finder で:
1. `.md` ファイルを選択して ⌘I（情報を見る）
2. 「このアプリケーションで開く」で **MarkdownViewer** を選択
3. 「すべてを変更…」をクリック

## セキュリティ / プライバシー

信頼できない `.md` を開いても安全なように、描画を行う WKWebView を次のように制限しています。

- **ネットワーク通信なし**：JS/CSS はすべてアプリ内に同梱。テレメトリ・解析・外部送信は一切なし。
- **Content-Security-Policy（nonce 方式）**：表示のたびに乱数 nonce を発行し、アプリ自身の `<script>` だけを許可。Markdown に埋め込まれた `<script>` や `<img onerror=…>` などの **JavaScript 実行を遮断**。
- **リモートリソースを遮断**：`img-src` をローカル（`mdvfile:` / `data:`）に限定し、`connect-src 'none'`。リモート画像によるトラッキングや外部通信を防止。
- **パストラバーサル対策**：ローカルファイル配信は Markdown ファイルのあるディレクトリ配下に封じ込め（`../` でのディレクトリ外参照を拒否）。
- **Mermaid は `securityLevel: 'strict'`** で描画。

## 注意

- App Sandbox は無効（ローカル配布前提）。アドホック署名でビルドするため、初回起動時に Gatekeeper の確認が出る場合は右クリック →「開く」を使用。
- ライブラリ更新時は `fetch-vendor.sh` のバージョンを変更して再取得・再ビルド。
