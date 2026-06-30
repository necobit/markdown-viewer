import AppKit

// アプリ内の外観設定。system はシステム設定に連動する。
enum AppearancePreference: Int {
    case system = 0
    case light = 1
    case dark = 2

    static let defaultsKey = "AppearancePreference"
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    // 開いているファイルパスごとのウィンドウコントローラを保持する。
    private var controllers: [String: ViewerWindowController] = [:]

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMainMenu()
        applyAppearance(currentAppearancePreference())
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - Appearance

    private func currentAppearancePreference() -> AppearancePreference {
        AppearancePreference(rawValue: UserDefaults.standard.integer(forKey: AppearancePreference.defaultsKey)) ?? .system
    }

    // NSApp.appearance を上書きすると全ウィンドウの effectiveAppearance が変わり、
    // 各 ViewerWindowController の KVO が再描画（Mermaid テーマ追従）を行う。
    private func applyAppearance(_ pref: AppearancePreference) {
        switch pref {
        case .system: NSApp.appearance = nil
        case .light:  NSApp.appearance = NSAppearance(named: .aqua)
        case .dark:   NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    @objc private func changeAppearance(_ sender: NSMenuItem) {
        guard let pref = AppearancePreference(rawValue: sender.tag) else { return }
        UserDefaults.standard.set(pref.rawValue, forKey: AppearancePreference.defaultsKey)
        applyAppearance(pref)
    }

    // Finder からのファイルオープン（複数同時も対応）。
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            openDocument(url)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    // メニューの「Open…」やコントローラから呼ばれる共通のオープン処理。
    func openDocument(_ url: URL) {
        let key = url.standardizedFileURL.path
        if let existing = controllers[key] {
            existing.showWindow()
            return
        }
        let controller = ViewerWindowController(fileURL: url) { [weak self] closedKey in
            self?.controllers.removeValue(forKey: closedKey)
        }
        controllers[key] = controller
        controller.showWindow()
    }

    // MARK: - Find（キーウィンドウの ViewerWindowController に転送）

    private func keyViewerController() -> ViewerWindowController? {
        NSApp.keyWindow?.delegate as? ViewerWindowController
    }

    @objc func performFindAction(_ sender: Any?) {
        keyViewerController()?.showFindBar()
    }

    @objc func findNextMenuAction(_ sender: Any?) {
        keyViewerController()?.findNextAction(sender)
    }

    @objc func findPrevMenuAction(_ sender: Any?) {
        keyViewerController()?.findPrevAction(sender)
    }

    @objc private func openDocumentPanel() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        if #available(macOS 11.0, *) {
            // UTType があれば絞り込みたいが、拡張子フィルタで十分。
        }
        panel.allowedFileTypes = ["md", "markdown", "mdown", "mkd", "mkdn", "markdn", "mdwn", "txt"]
        if panel.runModal() == .OK {
            for url in panel.urls { openDocument(url) }
        }
    }

    // MARK: - Menu

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // App menu
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu()
        appMenuItem.submenu = appMenu
        let appName = "Markdown Viewer"
        appMenu.addItem(withTitle: "About \(appName)", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "Hide \(appName)", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: "Quit \(appName)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        // File menu
        let fileMenuItem = NSMenuItem()
        mainMenu.addItem(fileMenuItem)
        let fileMenu = NSMenu(title: "File")
        fileMenuItem.submenu = fileMenu
        let openItem = NSMenuItem(title: "Open…", action: #selector(openDocumentPanel), keyEquivalent: "o")
        openItem.target = self
        fileMenu.addItem(openItem)
        fileMenu.addItem(NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        let reloadItem = NSMenuItem(title: "Reload", action: #selector(ViewerWindowController.reloadAction(_:)), keyEquivalent: "r")
        fileMenu.addItem(reloadItem)

        // Edit menu（テキスト選択・コピーを有効化）。
        // target を設定せず first responder（WKWebView）に解決させる。
        let editMenuItem = NSMenuItem()
        mainMenu.addItem(editMenuItem)
        let editMenu = NSMenu(title: "Edit")
        editMenuItem.submenu = editMenu
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(NSMenuItem.separator())
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenu.addItem(NSMenuItem.separator())
        // Find は AppDelegate を経由してキーウィンドウの ViewerWindowController に転送する。
        let findItem = NSMenuItem(title: "Find…", action: #selector(performFindAction(_:)), keyEquivalent: "f")
        findItem.target = self
        editMenu.addItem(findItem)
        let findNextItem = NSMenuItem(title: "Find Next", action: #selector(findNextMenuAction(_:)), keyEquivalent: "g")
        findNextItem.target = self
        editMenu.addItem(findNextItem)
        let findPrevItem = NSMenuItem(title: "Find Previous", action: #selector(findPrevMenuAction(_:)), keyEquivalent: "g")
        findPrevItem.keyEquivalentModifierMask = [.command, .shift]
        findPrevItem.target = self
        editMenu.addItem(findPrevItem)

        // View menu (zoom)
        let viewMenuItem = NSMenuItem()
        mainMenu.addItem(viewMenuItem)
        let viewMenu = NSMenu(title: "View")
        viewMenuItem.submenu = viewMenu
        viewMenu.addItem(NSMenuItem(title: "Actual Size", action: #selector(ViewerWindowController.zoomResetAction(_:)), keyEquivalent: "0"))
        viewMenu.addItem(NSMenuItem(title: "Zoom In", action: #selector(ViewerWindowController.zoomInAction(_:)), keyEquivalent: "+"))
        viewMenu.addItem(NSMenuItem(title: "Zoom Out", action: #selector(ViewerWindowController.zoomOutAction(_:)), keyEquivalent: "-"))
        viewMenu.addItem(NSMenuItem.separator())

        // Appearance submenu（System / Light / Dark）
        let appearanceItem = NSMenuItem(title: "Appearance", action: nil, keyEquivalent: "")
        let appearanceMenu = NSMenu(title: "Appearance")
        appearanceItem.submenu = appearanceMenu
        let appearanceOptions: [(String, AppearancePreference)] = [
            ("System", .system), ("Light", .light), ("Dark", .dark)
        ]
        for (title, pref) in appearanceOptions {
            let item = NSMenuItem(title: title, action: #selector(changeAppearance(_:)), keyEquivalent: "")
            item.tag = pref.rawValue
            item.target = self
            appearanceMenu.addItem(item)
        }
        viewMenu.addItem(appearanceItem)

        // Window menu
        let windowMenuItem = NSMenuItem()
        mainMenu.addItem(windowMenuItem)
        let windowMenu = NSMenu(title: "Window")
        windowMenuItem.submenu = windowMenu
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        NSApp.windowsMenu = windowMenu

        NSApp.mainMenu = mainMenu
    }

    // 現在の外観設定にチェックマークを表示する。
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(changeAppearance(_:)) {
            menuItem.state = (menuItem.tag == currentAppearancePreference().rawValue) ? .on : .off
        }
        return true
    }
}
