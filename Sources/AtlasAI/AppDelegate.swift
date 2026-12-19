import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let orchestrator = Orchestrator()
    private var wakeWordItem: NSMenuItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        DebugLog.log("=== \(AppInfo.name) \(AppInfo.version) launched (pid \(ProcessInfo.processInfo.processIdentifier)) ===")
        NSApp.setActivationPolicy(.accessory)

        orchestrator.start()
        installStandardEditMenu()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = AppLogo.statusBarImage()
            ?? NSImage(systemSymbolName: "sidebar.right", accessibilityDescription: AppInfo.name)
        statusItem.button?.toolTip = AppInfo.name

        let menu = NSMenu()
        menu.addItem(item("Show or Hide Panel", #selector(togglePanel), key: "a"))
        wakeWordItem = item("Voice Wake Words", #selector(toggleWakeWords), key: "w")
        menu.addItem(wakeWordItem)
        menu.addItem(item("Tasks", #selector(showTasks), key: "t"))
        menu.addItem(.separator())
        menu.addItem(item("Set Up\u{2026}", #selector(showSetup), key: ""))
        menu.addItem(item("Settings\u{2026}", #selector(showSettings), key: ","))
        menu.addItem(.separator())
        menu.addItem(item("Quit \(AppInfo.name)", #selector(quit), key: "q"))
        menu.delegate = self
        statusItem.menu = menu

    }

    private func item(_ title: String, _ action: Selector, key: String) -> NSMenuItem {
        let menuItem = NSMenuItem(title: title, action: action, keyEquivalent: key)
        menuItem.target = self
        return menuItem
    }

    private func installStandardEditMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit \(AppInfo.name)", action: #selector(quit), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        NSApp.mainMenu = mainMenu
    }

    @objc private func togglePanel() { orchestrator.togglePanel() }
    @objc private func showTasks() { orchestrator.showTasks() }
    @objc private func toggleWakeWords() { orchestrator.toggleWakeWordListening() }
    @objc private func showSetup() { orchestrator.showSetup() }
    @objc private func showSettings() { orchestrator.showSettings() }
    @objc private func quit() { NSApp.terminate(nil) }

    func menuWillOpen(_ menu: NSMenu) {
        wakeWordItem.state = orchestrator.isWakeWordActive ? .on : .off
    }

    func applicationWillTerminate(_ notification: Notification) {
        orchestrator.shutdown()
    }
}
