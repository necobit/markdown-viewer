import AppKit

// アプリのエントリポイント。nib を使わず手動で NSApplication を起動する。
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
