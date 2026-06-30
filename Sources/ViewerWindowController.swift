import AppKit
import WebKit

// 1 つの Markdown ファイルに対応するウィンドウ。WKWebView での描画、
// ファイル変更監視による自動リロード、ダーク/ライト切替への追従を担う。
final class ViewerWindowController: NSObject, NSWindowDelegate, WKNavigationDelegate, NSSearchFieldDelegate {
    private let fileURL: URL
    private let key: String
    private let onClose: (String) -> Void

    private var window: NSWindow!
    private var webView: WKWebView!

    // 検索バー関連
    private var findBar: NSView!
    private var findField: NSSearchField!
    private var findStatusLabel: NSTextField!
    private var findBarHeight: NSLayoutConstraint!
    private var lastFindQuery: String = ""
    private static let findBarHeightValue: CGFloat = 36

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
        webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = self
        webView.allowsMagnification = true
        webView.setValue(false, forKey: "drawsBackground") // 透過させ body の背景を見せる
        webView.translatesAutoresizingMaskIntoConstraints = false

        findBar = buildFindBar()
        findBar.translatesAutoresizingMaskIntoConstraints = false

        let container = NSView(frame: frame)
        container.addSubview(findBar)
        container.addSubview(webView)

        findBarHeight = findBar.heightAnchor.constraint(equalToConstant: 0)
        NSLayoutConstraint.activate([
            findBar.topAnchor.constraint(equalTo: container.topAnchor),
            findBar.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            findBar.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            findBarHeight,

            webView.topAnchor.constraint(equalTo: findBar.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])

        window = NSWindow(
            contentRect: frame,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = fileURL.lastPathComponent
        window.representedURL = fileURL
        window.contentView = container
        window.delegate = self
        window.isReleasedWhenClosed = false
        window.setFrameAutosaveName("MarkdownViewerWindow")
        window.center()
    }

    private func buildFindBar() -> NSView {
        let view = NSView()
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        view.layer?.masksToBounds = true

        // 下端に薄い区切り線。
        let separator = NSBox()
        separator.boxType = .separator
        separator.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(separator)

        findField = NSSearchField()
        findField.placeholderString = "ページ内検索"
        findField.translatesAutoresizingMaskIntoConstraints = false
        findField.delegate = self
        findField.sendsWholeSearchString = false
        findField.sendsSearchStringImmediately = true

        let prevBtn = NSButton(title: "‹", target: self, action: #selector(findPrevAction(_:)))
        prevBtn.bezelStyle = .rounded
        prevBtn.translatesAutoresizingMaskIntoConstraints = false
        prevBtn.toolTip = "前を検索 (⇧⌘G)"

        let nextBtn = NSButton(title: "›", target: self, action: #selector(findNextAction(_:)))
        nextBtn.bezelStyle = .rounded
        nextBtn.translatesAutoresizingMaskIntoConstraints = false
        nextBtn.toolTip = "次を検索 (⌘G)"

        findStatusLabel = NSTextField(labelWithString: "")
        findStatusLabel.translatesAutoresizingMaskIntoConstraints = false
        findStatusLabel.textColor = .secondaryLabelColor
        findStatusLabel.font = .systemFont(ofSize: 11)

        let doneBtn = NSButton(title: "完了", target: self, action: #selector(closeFindBarAction(_:)))
        doneBtn.bezelStyle = .rounded
        doneBtn.translatesAutoresizingMaskIntoConstraints = false
        doneBtn.toolTip = "閉じる (Esc)"

        view.addSubview(findField)
        view.addSubview(prevBtn)
        view.addSubview(nextBtn)
        view.addSubview(findStatusLabel)
        view.addSubview(doneBtn)

        NSLayoutConstraint.activate([
            findField.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            findField.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            findField.widthAnchor.constraint(equalToConstant: 260),

            prevBtn.leadingAnchor.constraint(equalTo: findField.trailingAnchor, constant: 8),
            prevBtn.centerYAnchor.constraint(equalTo: view.centerYAnchor),

            nextBtn.leadingAnchor.constraint(equalTo: prevBtn.trailingAnchor, constant: 4),
            nextBtn.centerYAnchor.constraint(equalTo: view.centerYAnchor),

            findStatusLabel.leadingAnchor.constraint(equalTo: nextBtn.trailingAnchor, constant: 12),
            findStatusLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            findStatusLabel.trailingAnchor.constraint(lessThanOrEqualTo: doneBtn.leadingAnchor, constant: -8),

            doneBtn.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            doneBtn.centerYAnchor.constraint(equalTo: view.centerYAnchor),

            separator.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            separator.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            separator.heightAnchor.constraint(equalToConstant: 1),
        ])
        return view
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

    // MARK: - Find

    func showFindBar() {
        findBarHeight.constant = Self.findBarHeightValue
        findField.selectText(nil)
        window.makeFirstResponder(findField)
    }

    func closeFindBar() {
        findBarHeight.constant = 0
        findField.stringValue = ""
        findStatusLabel.stringValue = ""
        clearWebSelection()
        window.makeFirstResponder(webView)
    }

    @objc func closeFindBarAction(_ sender: Any?) { closeFindBar() }

    @objc func findNextAction(_ sender: Any?) {
        runFind(query: currentFindQuery(), backwards: false)
    }

    @objc func findPrevAction(_ sender: Any?) {
        runFind(query: currentFindQuery(), backwards: true)
    }

    private func currentFindQuery() -> String {
        let q = findField.stringValue
        return q.isEmpty ? lastFindQuery : q
    }

    private func runFind(query: String, backwards: Bool) {
        guard !query.isEmpty else {
            findStatusLabel.stringValue = ""
            clearWebSelection()
            return
        }
        lastFindQuery = query
        let qLit = jsStringLiteral(query)
        let script = "window.mdvFind && window.mdvFind.find(\(qLit), \(backwards ? "true" : "false"))"
        webView.evaluateJavaScript(script) { [weak self] result, _ in
            guard let self else { return }
            let dict = result as? [String: Any]
            let total = (dict?["total"] as? NSNumber)?.intValue ?? 0
            let index = (dict?["index"] as? NSNumber)?.intValue ?? 0
            if total == 0 {
                self.findStatusLabel.stringValue = "見つかりません"
            } else {
                self.findStatusLabel.stringValue = "\(index)/\(total)"
            }
        }
    }

    private func clearWebSelection() {
        webView.evaluateJavaScript("window.mdvFind && window.mdvFind.clear()") { _, _ in }
    }

    // 任意の文字列を JS 文字列リテラルに変換する（クォート・改行を安全にエスケープ）。
    private func jsStringLiteral(_ s: String) -> String {
        if let data = try? JSONSerialization.data(withJSONObject: [s], options: []),
           let str = String(data: data, encoding: .utf8),
           str.count >= 2 {
            // ["..."] の外側 [ ] を外す。
            return String(str.dropFirst().dropLast())
        }
        return "\"\""
    }

    // NSSearchFieldDelegate: 入力中のインクリメンタル検索。
    func controlTextDidChange(_ obj: Notification) {
        let q = findField.stringValue
        if q.isEmpty {
            findStatusLabel.stringValue = ""
            clearWebSelection()
            return
        }
        runFind(query: q, backwards: false)
    }

    // Esc で閉じ、Return / Shift+Return で前後を検索。
    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            closeFindBar()
            return true
        }
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            let backwards = NSEvent.modifierFlags.contains(.shift)
            runFind(query: findField.stringValue, backwards: backwards)
            return true
        }
        return false
    }

    // MARK: - WKNavigationDelegate

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        // 検索バーが開いている場合は再描画後に再ハイライトする。
        if findBarHeight.constant > 0, !findField.stringValue.isEmpty {
            runFind(query: findField.stringValue, backwards: false)
        }
    }

    // MARK: - NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        stopWatching()
        NSApp.removeObserver(self, forKeyPath: "effectiveAppearance")
        onClose(key)
    }
}
