import WebKit
import UniformTypeIdentifiers

// 画像など、Markdown から参照されるローカルファイルを配信するスキームハンドラ。
// loadHTMLString + baseURL("mdvfile://localhost/") で読み込むことで、
// file:// の loadHTMLString アクセス制限を回避してローカル画像を表示できる。
final class LocalFileSchemeHandler: NSObject, WKURLSchemeHandler {
    static let scheme = "mdvfile"
    private let baseDir: URL

    init(baseDir: URL) {
        self.baseDir = baseDir.standardizedFileURL
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url else {
            urlSchemeTask.didFailWithError(URLError(.badURL))
            return
        }

        // パス（先頭の "/" を除去）を baseDir 配下に解決する。
        var rel = url.path
        while rel.hasPrefix("/") { rel.removeFirst() }
        let decoded = rel.removingPercentEncoding ?? rel

        let fileURL = baseDir.appendingPathComponent(decoded).standardizedFileURL

        // パストラバーサル対策: 解決後パスが baseDir 配下に収まっているか検査する。
        // standardizedFileURL で "../" は解決済みのため、接頭辞一致で封じ込めできる。
        let basePrefix = baseDir.path.hasSuffix("/") ? baseDir.path : baseDir.path + "/"
        guard fileURL.path.hasPrefix(basePrefix) else {
            urlSchemeTask.didFailWithError(URLError(.noPermissionsToReadFile))
            return
        }

        guard let data = try? Data(contentsOf: fileURL) else {
            urlSchemeTask.didFailWithError(URLError(.fileDoesNotExist))
            return
        }

        let mime = Self.mimeType(for: fileURL)
        let response = HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: [
                "Content-Type": mime,
                "Content-Length": "\(data.count)",
                "Access-Control-Allow-Origin": "*"
            ]
        )!
        urlSchemeTask.didReceive(response)
        urlSchemeTask.didReceive(data)
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {
        // 同期的に応答を返しきっているため特別な処理は不要。
    }

    private static func mimeType(for url: URL) -> String {
        if let type = UTType(filenameExtension: url.pathExtension),
           let mime = type.preferredMIMEType {
            return mime
        }
        return "application/octet-stream"
    }
}
