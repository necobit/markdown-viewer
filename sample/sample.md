# Markdown Viewer 動作確認

これは **MarkdownViewer.app** の表示テスト用ファイルです。

## 画像（相対パス）

![ロゴ](img/logo.svg)

## テキスト整形

- 箇条書き
- **太字** と *斜体* と `インラインコード`
- [リンク](https://github.com)

> 引用ブロックの表示確認。

1. 番号付き
2. リスト

## 表

| 機能 | 状態 |
|------|------|
| Mermaid | ✅ |
| 画像 | ✅ |
| ハイライト | ✅ |
| ダークモード | ✅ |

## コードハイライト

```swift
func greet(_ name: String) -> String {
    return "Hello, \(name)!"
}
print(greet("world"))
```

```python
def fib(n):
    a, b = 0, 1
    for _ in range(n):
        a, b = b, a + b
    return a
```

## Mermaid 図

```mermaid
flowchart TD
    A[Finder で .md をダブルクリック] --> B{MarkdownViewer}
    B --> C[marked で HTML 化]
    B --> D[mermaid で図を描画]
    B --> E[画像をスキームハンドラで配信]
    C --> F[表示]
    D --> F
    E --> F
```

```mermaid
sequenceDiagram
    participant U as ユーザー
    participant F as Finder
    participant A as MarkdownViewer
    U->>F: .md をダブルクリック
    F->>A: open(url)
    A->>A: レンダリング
    A-->>U: 表示
```

## 数式風テキスト・絵文字

ターミナルから `open -a MarkdownViewer sample.md` で起動できます 🎉
