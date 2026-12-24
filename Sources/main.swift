import AppKit
import Combine

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private let store = Store()
    private let watcher = Watcher()
    private var statusItem: NSStatusItem!
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        store.onChange = { [weak self] in self?.apply() }
        apply()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.store.reloadLayout()
        }
        if store.links.isEmpty { showSettings() }
        // gigowat の Mac アプリ共通の更新確認
        UserDefaults.standard.register(defaults: ["checkUpdates": true])
        if UserDefaults.standard.bool(forKey: "checkUpdates") { GigowatUpdater.shared.checkOnLaunch(slug: "edgelinker") }
    }

    private func apply() {
        watcher.apply(store)
        let image = NSImage(systemSymbolName: "point.topleft.down.to.point.bottomright.curvepath", accessibilityDescription: "EdgeLinker")
        image?.isTemplate = true
        statusItem.button?.image = image
        statusItem.button?.appearsDisabled = !store.enabled
        statusItem.button?.toolTip = "EdgeLinker"
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let toggle = menu.addItem(withTitle: "有効", action: #selector(toggleEnabled), keyEquivalent: "")
        toggle.state = store.enabled ? .on : .off
        menu.addItem(withTitle: "接続の設定…", action: #selector(showSettings), keyEquivalent: ",")
        menu.addItem(.separator())
        menu.addItem(withTitle: "アップデートを確認…", action: #selector(checkNow), keyEquivalent: "")
        let auto = menu.addItem(withTitle: "起動時に新しい版を確認", action: #selector(toggleUpdates), keyEquivalent: "")
        auto.state = UserDefaults.standard.bool(forKey: "checkUpdates") ? .on : .off
        menu.addItem(withTitle: "EdgeLinker のページを開く", action: #selector(openPage), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "EdgeLinker を終了", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        for item in menu.items where item.action != #selector(NSApplication.terminate(_:)) { item.target = self }
    }

    @MainActor @objc private func checkNow() { GigowatUpdater.shared.checkNow(slug: "edgelinker") }
    @objc private func toggleUpdates() {
        UserDefaults.standard.set(!UserDefaults.standard.bool(forKey: "checkUpdates"), forKey: "checkUpdates")
    }
    @objc private func openPage() { NSWorkspace.shared.open(URL(string: "https://edgelinker.gigowat.com/")!) }

    @objc private func toggleEnabled() { store.enabled.toggle() }

    @objc private func showSettings() {
        if window == nil {
            let w = makeSettingsWindow(store)
            w.delegate = self
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    /// 閉じたら図ごと手放し、常駐中は描画もメモリも使わない
    func windowWillClose(_ notification: Notification) {
        window?.contentView = nil
        window = nil
    }

    /// 起動中にもう一度開いたら設定画面を出す（メニューバーのアイコンが隠れていても開ける）
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showSettings()
        return false
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
