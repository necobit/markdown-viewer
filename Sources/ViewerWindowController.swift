import AppKit
import WebKit

// 1 つの Markdown ファイルに対応するウィンドウ。WKWebView での描画、
// ファイル変更監視による自動リロード、ダーク/ライト切替への追従を担う。
final class ViewerWindowController: NSObject, NSWindowDelegate, WKNavigationDelegate {
    private let fileURL: URL
    private let key: String
    private let onClose: (String) -> Void

    private var window: NSWindow!
    private var webView: WKWebView!

    private var fileWatcher: DispatchSourceFileSystemObject?
    private var watchedFD: Int32 = -1
    private var debounceWork: DispatchWorkItem?
    private var pendingScroll: Double = 0

    init(fileURL: URL, onClose: @escaping (String) -> Void) {
        self.fileURL = fileURL.standardizedFileURL
        self.key = fileURL.standardizedFileURL.path
        self.onClose = onClose
        super.init()
        buildWindow()
        render(initialScroll: 0)
        startWatching()
        // システム外観の変更を監視し、Mermaid テーマを追従させる。
        NSApp.addObserver(self, forKeyPath: "effectiveAppearance", options: [], context: nil)
    }

    private func buildWindow() {
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(LocalFileSchemeHandler(baseDir: fileURL.deletingLastPathComponent()),
                                   forURLScheme: LocalFileSchemeHandler.scheme)

        let frame = NSRect(x: 0, y: 0, width: 900, height: 800)
        webView = WKWebView(frame: frame, configuration: config)
        webView.navigationDelegate = self
        webView.allowsMagnification = true
        webView.setValue(false, forKey: "drawsBackground") // 透過させ body の背景を見せる

        window = NSWindow(
            contentRect: frame,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = fileURL.lastPathComponent
        window.representedURL = fileURL
        window.contentView = webView
        window.delegate = self
        window.isReleasedWhenClosed = false
        window.setFrameAutosaveName("MarkdownViewerWindow")
        window.center()
    }

    func showWindow() {
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - Rendering

    private func isDark() -> Bool {
        let name = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua])
        return name == .darkAqua
    }

    private func render(initialScroll: Double) {
        let markdown = (try? String(contentsOf: fileURL, encoding: .utf8)) ?? "# 読み込みエラー\n\nファイルを読み込めませんでした:\n\n`\(fileURL.path)`"
        let html = MarkdownRenderer.html(markdown: markdown, isDark: isDark(), initialScroll: initialScroll)
        let base = URL(string: "\(LocalFileSchemeHandler.scheme)://localhost/")!
        webView.loadHTMLString(html, baseURL: base)
    }

    // 現在のスクロール位置を保ったまま再描画する。
    private func reload() {
        webView.evaluateJavaScript("window.scrollY") { [weak self] result, _ in
            let scroll = (result as? Double) ?? (result as? NSNumber)?.doubleValue ?? 0
            self?.render(initialScroll: scroll)
        }
    }

    // MARK: - File watching

    private func startWatching() {
        stopWatching()
        let fd = open(fileURL.path, O_EVTONLY)
        guard fd >= 0 else { return }
        watchedFD = fd
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .delete, .rename, .extend],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            guard let self else { return }
            let flags = source.data
            if flags.contains(.delete) || flags.contains(.rename) {
                // アトミック保存（rename 置換）で fd が外れるため監視を張り直す。
                self.scheduleReload(rearmWatch: true)
            } else {
                self.scheduleReload(rearmWatch: false)
            }
        }
        source.setCancelHandler { [weak self] in
            if let fd = self?.watchedFD, fd >= 0 { close(fd) }
            self?.watchedFD = -1
        }
        fileWatcher = source
        source.resume()
    }

    private func stopWatching() {
        fileWatcher?.cancel()
        fileWatcher = nil
    }

    // 連続イベントをまとめてからリロードする（デバウンス）。
    private func scheduleReload(rearmWatch: Bool) {
        debounceWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if rearmWatch { self.startWatching() }
            // 置換直後はまだ書き込み途中のことがあるため少し待ってから読む。
            if FileManager.default.fileExists(atPath: self.fileURL.path) {
                self.reload()
            }
        }
        debounceWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
    }

    // MARK: - Appearance

    override func observeValue(forKeyPath keyPath: String?, of object: Any?,
                              change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?) {
        if keyPath == "effectiveAppearance" {
            reload()
        }
    }

    // MARK: - Menu actions

    @objc func reloadAction(_ sender: Any?) { reload() }
    @objc func zoomInAction(_ sender: Any?) { webView.magnification = min(webView.magnification + 0.1, 3.0) }
    @objc func zoomOutAction(_ sender: Any?) { webView.magnification = max(webView.magnification - 0.1, 0.4) }
    @objc func zoomResetAction(_ sender: Any?) { webView.magnification = 1.0 }

    // MARK: - NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        stopWatching()
        NSApp.removeObserver(self, forKeyPath: "effectiveAppearance")
        onClose(key)
    }
}
