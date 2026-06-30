import Foundation

// Markdown テキストから、必要な JS/CSS をすべてインライン埋め込みした
// 自己完結 HTML を生成する。外部参照を作らないため完全オフラインで動作する。
enum MarkdownRenderer {

    // vendor ファイルの読み込み結果をキャッシュ（毎回ディスクを読まない）。
    private static var cache: [String: String] = [:]

    private static func vendor(_ name: String) -> String {
        if let cached = cache[name] { return cached }
        guard let url = Bundle.main.url(forResource: name, withExtension: nil, subdirectory: "vendor"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            return ""
        }
        cache[name] = text
        return text
    }

    /// - Parameters:
    ///   - markdown: 表示する Markdown 本文
    ///   - isDark: 現在ダーク外観かどうか（Mermaid テーマの出し分けに使用）
    ///   - initialScroll: 描画後に復元するスクロール位置（px）
    static func html(markdown: String, isDark: Bool, initialScroll: Double) -> String {
        let markdownIt = vendor("markdown-it.min.js")
        let mermaid = vendor("mermaid.min.js")
        let hljs = vendor("highlight.min.js")
        let githubCSS = vendor("github-markdown.css")
        let hlLight = vendor("highlight-github.css")
        let hlDark = vendor("highlight-github-dark.css")

        // 本文はエスケープ事故を避けるため base64 で受け渡しする。
        let b64 = Data(markdown.utf8).base64EncodedString()
        let mermaidTheme = isDark ? "dark" : "default"

        // CSP 用の per-render nonce。自前の <script> だけを許可し、
        // Markdown 由来の <img onerror> や注入された <script> の実行を遮断する。
        let nonce = UUID().uuidString

        return """
        <!DOCTYPE html>
        <html lang="ja">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'nonce-\(nonce)' 'unsafe-eval'; style-src 'unsafe-inline'; img-src 'self' mdvfile: data:; font-src data:; connect-src 'none'; base-uri 'none'; form-action 'none'">
        <style>
        \(githubCSS)
        </style>
        <style>
        @media (prefers-color-scheme: light) {
        \(hlLight)
        }
        @media (prefers-color-scheme: dark) {
        \(hlDark)
        }
        </style>
        <style>
        :root { color-scheme: light dark; }
        html, body { margin: 0; padding: 0; }
        body { background: #ffffff; }
        @media (prefers-color-scheme: dark) { body { background: #0d1117; } }
        .markdown-body { max-width: 980px; margin: 0 auto; padding: 32px 48px; box-sizing: border-box; }
        .markdown-body pre.mermaid { background: transparent; padding: 8px 0; text-align: center; border: 0; overflow: visible; }
        .markdown-body .mdv-error { color: #cf222e; white-space: pre-wrap; font-family: ui-monospace, monospace; }
        @media (prefers-color-scheme: dark) { .markdown-body .mdv-error { color: #ff7b72; } }
        @media (max-width: 767px) { .markdown-body { padding: 16px; } }
        mark.mdv-find { background: #ffe066; color: inherit; padding: 0; border-radius: 2px; }
        mark.mdv-find-current { background: #ff9f1a; outline: 2px solid #d97700; outline-offset: 1px; }
        @media (prefers-color-scheme: dark) {
          mark.mdv-find { background: #6b5300; color: inherit; }
          mark.mdv-find-current { background: #c87a00; outline-color: #ffae42; }
        }
        </style>
        </head>
        <body>
        <article class="markdown-body" id="content"></article>
        <script nonce="\(nonce)">\(markdownIt)</script>
        <script nonce="\(nonce)">\(hljs)</script>
        <script nonce="\(nonce)">\(mermaid)</script>
        <script nonce="\(nonce)">
        (function () {
          var mdB64 = "\(b64)";
          var isDark = window.matchMedia('(prefers-color-scheme: dark)').matches;
          var initialScroll = \(initialScroll);
          var md = new TextDecoder('utf-8').decode(Uint8Array.from(atob(mdB64), function (c) { return c.charCodeAt(0); }));
          var content = document.getElementById('content');

          try {
            // marked は JavaScriptCore 上で O(n²) になり大きい文書で白画面が続くため
            // markdown-it を使用。html: true / linkify: true で marked(gfm) と挙動を揃える。
            var parser = markdownit({ html: true, linkify: true, breaks: false });
            content.innerHTML = parser.render(md);
          } catch (e) {
            content.innerHTML = '<pre class="mdv-error">Markdown parse error: ' + (e && e.message ? e.message : e) + '</pre>';
            restoreScroll();
            return;
          }

          // ```mermaid コードブロックを mermaid 描画用の <pre class="mermaid"> に変換する。
          content.querySelectorAll('code.language-mermaid').forEach(function (code) {
            var pre = code.closest('pre');
            if (!pre) return;
            var holder = document.createElement('pre');
            holder.className = 'mermaid';
            holder.textContent = code.textContent;
            pre.replaceWith(holder);
          });

          // 残りのコードブロックにシンタックスハイライトを適用する。
          content.querySelectorAll('pre code').forEach(function (el) {
            try { hljs.highlightElement(el); } catch (e) {}
          });

          var hasMermaid = content.querySelector('.mermaid') != null;
          if (hasMermaid) {
            try {
              mermaid.initialize({ startOnLoad: false, theme: '\(mermaidTheme)', securityLevel: 'strict' });
              mermaid.run({ querySelector: '.mermaid' }).then(restoreScroll).catch(function (e) {
                restoreScroll();
              });
            } catch (e) {
              restoreScroll();
            }
          } else {
            restoreScroll();
          }

          function restoreScroll() {
            if (initialScroll > 0) {
              window.scrollTo(0, initialScroll);
              // mermaid 描画でレイアウトが伸びる場合に備えて次フレームでも復元。
              requestAnimationFrame(function () { window.scrollTo(0, initialScroll); });
            }
          }

          // ページ内検索 API。Swift 側から window.mdvFind.find / clear を呼び出す。
          window.mdvFind = (function () {
            var marks = [];
            var current = -1;
            var savedQuery = '';

            function escapeRegExp(s) {
              return s.replace(/[.*+?^${}()|[\\]\\\\]/g, '\\\\$&');
            }

            function isExcluded(el) {
              for (var n = el; n; n = n.parentNode) {
                if (n.nodeType !== 1) continue;
                var tag = n.tagName;
                if (tag === 'SCRIPT' || tag === 'STYLE') return true;
                if (n.classList && n.classList.contains('mermaid')) return true;
              }
              return false;
            }

            function clear() {
              for (var i = 0; i < marks.length; i++) {
                var m = marks[i];
                var p = m.parentNode;
                if (!p) continue;
                while (m.firstChild) p.insertBefore(m.firstChild, m);
                p.removeChild(m);
                p.normalize();
              }
              marks = [];
              current = -1;
              savedQuery = '';
            }

            function highlightAll(query) {
              clear();
              if (!query) return 0;
              savedQuery = query;
              var root = document.getElementById('content');
              if (!root) return 0;
              var re = new RegExp(escapeRegExp(query), 'gi');
              var walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT, {
                acceptNode: function (node) {
                  if (!node.nodeValue) return NodeFilter.FILTER_REJECT;
                  if (isExcluded(node.parentNode)) return NodeFilter.FILTER_REJECT;
                  return NodeFilter.FILTER_ACCEPT;
                }
              });
              var nodes = [];
              var n;
              while ((n = walker.nextNode())) nodes.push(n);
              for (var i = 0; i < nodes.length; i++) {
                var tn = nodes[i];
                var text = tn.nodeValue;
                re.lastIndex = 0;
                var frag = null;
                var lastIndex = 0;
                var local = [];
                var m;
                while ((m = re.exec(text)) !== null) {
                  if (!frag) frag = document.createDocumentFragment();
                  if (m.index > lastIndex) {
                    frag.appendChild(document.createTextNode(text.slice(lastIndex, m.index)));
                  }
                  var mk = document.createElement('mark');
                  mk.className = 'mdv-find';
                  mk.textContent = m[0];
                  frag.appendChild(mk);
                  local.push(mk);
                  lastIndex = m.index + m[0].length;
                  if (m[0].length === 0) re.lastIndex++;
                }
                if (frag) {
                  if (lastIndex < text.length) {
                    frag.appendChild(document.createTextNode(text.slice(lastIndex)));
                  }
                  tn.parentNode.replaceChild(frag, tn);
                  for (var k = 0; k < local.length; k++) marks.push(local[k]);
                }
              }
              return marks.length;
            }

            function setCurrent(i) {
              for (var k = 0; k < marks.length; k++) {
                marks[k].classList.toggle('mdv-find-current', k === i);
              }
              current = i;
              var t = marks[i];
              if (t && t.scrollIntoView) {
                t.scrollIntoView({ block: 'center', inline: 'nearest' });
              }
            }

            function find(query, backwards) {
              if (query !== savedQuery) {
                highlightAll(query);
                current = -1;
              }
              if (marks.length === 0) return { total: 0, index: 0 };
              if (current < 0) {
                current = 0;
              } else {
                current = backwards
                  ? (current - 1 + marks.length) % marks.length
                  : (current + 1) % marks.length;
              }
              setCurrent(current);
              return { total: marks.length, index: current + 1 };
            }

            return { find: find, clear: clear };
          })();
        })();
        </script>
        </body>
        </html>
        """
    }
}
