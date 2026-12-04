import AppKit

/// The menu-bar icon and its menu: every setting is one click away.
/// The menu is rebuilt each time it opens, so it always reflects the current state.
final class StatusMenuController: NSObject, NSMenuDelegate {

    private let settings: Settings
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()

    static let repositoryURL = URL(string: "https://github.com/erics-serious/winsnap-macos")!

    init(settings: Settings) {
        self.settings = settings
        super.init()

        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "rectangle.split.2x2", accessibilityDescription: "WinSnap")
            image?.isTemplate = true // adapts to light / dark menu bar
            button.image = image
            if image == nil { button.title = "▦" } // fallback, should never happen
            button.toolTip = "WinSnap"
        }
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
    }

    // MARK: NSMenuDelegate

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        let header = NSMenuItem(title: "WinSnap \(version)", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        if !Permissions.isTrusted {
            menu.addItem(item("⚠️ Grant Accessibility Access…", #selector(openAccessibility)))
        }
        menu.addItem(.separator())

        menu.addItem(toggle("Snap by dragging to screen edges", settings.dragSnapEnabled, #selector(toggleDragSnap)))
        menu.addItem(toggle("Snap layouts on maximize button hover", settings.hoverLayoutsEnabled, #selector(toggleHover)))
        menu.addItem(toggle("Snap bar when dragging to the top", settings.snapBarEnabled, #selector(toggleSnapBar)))
        menu.addItem(toggle("Snap Assist", settings.snapAssistEnabled, #selector(toggleSnapAssist)))
        menu.addItem(toggle("Keyboard shortcuts (⌃⌥ + arrows, ⌃⌥Z)", settings.hotkeysEnabled, #selector(toggleHotkeys)))
        menu.addItem(toggle("Restore size when dragging a snapped window", settings.restoreSizeOnDrag,
                            #selector(toggleRestoreSize)))

        menu.addItem(.separator())
        menu.addItem(submenu("Gap between windows", values: [0, 4, 8, 12, 16], current: settings.windowGap,
                             label: { $0 == 0 ? "None" : "\(Int($0)) pt" }, action: #selector(setGap)))
        menu.addItem(submenu("Hover delay", values: [0.2, 0.35, 0.5, 0.8], current: settings.hoverDelay,
                             label: { "\(Int($0 * 1000)) ms" }, action: #selector(setHoverDelay)))

        if NativeTiling.isAvailable {
            menu.addItem(toggle("macOS built-in edge tiling", NativeTiling.isDragTilingEnabled,
                                #selector(toggleNativeTiling)))
        }

        menu.addItem(.separator())
        menu.addItem(toggle("Launch at login", LaunchAtLogin.isEnabled, #selector(toggleLaunchAtLogin)))
        menu.addItem(item("Keyboard Shortcuts…", #selector(showShortcuts)))
        menu.addItem(item("About WinSnap", #selector(showAbout)))
        menu.addItem(.separator())
        menu.addItem(item("Quit WinSnap", #selector(quit), key: "q"))
    }

    // MARK: Item factories

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let menuItem = NSMenuItem(title: title, action: action, keyEquivalent: key)
        menuItem.target = self
        return menuItem
    }

    private func toggle(_ title: String, _ isOn: Bool, _ action: Selector) -> NSMenuItem {
        let menuItem = item(title, action)
        menuItem.state = isOn ? .on : .off
        return menuItem
    }

    private func submenu(
        _ title: String,
        values: [Double],
        current: Double,
        label: (Double) -> String,
        action: Selector
    ) -> NSMenuItem {
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        for value in values {
            let child = item(label(value), action)
            child.representedObject = value
            child.state = abs(value - current) < 0.001 ? .on : .off
            submenu.addItem(child)
        }
        parent.submenu = submenu
        return parent
    }

    // MARK: Actions

    @objc private func openAccessibility() {
        Permissions.requestAccess()
        Permissions.openAccessibilitySettings()
    }

    @objc private func toggleDragSnap() { settings.dragSnapEnabled.toggle() }
    @objc private func toggleHover() { settings.hoverLayoutsEnabled.toggle() }
    @objc private func toggleSnapBar() { settings.snapBarEnabled.toggle() }
    @objc private func toggleSnapAssist() { settings.snapAssistEnabled.toggle() }
    @objc private func toggleHotkeys() { settings.hotkeysEnabled.toggle() }
    @objc private func toggleRestoreSize() { settings.restoreSizeOnDrag.toggle() }

    @objc private func setGap(_ sender: NSMenuItem) {
        if let value = sender.representedObject as? Double { settings.windowGap = value }
    }

    @objc private func setHoverDelay(_ sender: NSMenuItem) {
        if let value = sender.representedObject as? Double { settings.hoverDelay = value }
    }

    @objc private func toggleNativeTiling() {
        NativeTiling.setDragTilingEnabled(!NativeTiling.isDragTilingEnabled)
    }

    @objc private func toggleLaunchAtLogin() {
        LaunchAtLogin.setEnabled(!LaunchAtLogin.isEnabled)
        if LaunchAtLogin.requiresApproval { LaunchAtLogin.openLoginItemsSettings() }
    }

    @objc private func showShortcuts() {
        let alert = NSAlert()
        alert.messageText = "WinSnap keyboard shortcuts"
        alert.informativeText = """
        ⌃⌥←   Snap left  (again: other display / cycle)
        ⌃⌥→   Snap right (again: other display / cycle)
        ⌃⌥↑   Maximize · half → top quarter
        ⌃⌥↓   Restore · half → bottom quarter · minimize
        ⌃⌥Z   Open Snap Layouts for the active window

        Windows equivalents: ⊞ + arrows and ⊞ + Z.
        In Snap Layouts and Snap Assist: arrows, Return, Escape.
        """
        present(alert)
    }

    @objc private func showAbout() {
        let alert = NSAlert()
        alert.messageText = "WinSnap"
        alert.informativeText = """
        Windows 11-style window snapping for macOS.
        Lightweight, open source (MIT).

        github.com/erics-serious/winsnap-macos
        """
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Open on GitHub")
        if present(alert) == .alertSecondButtonReturn {
            NSWorkspace.shared.open(Self.repositoryURL)
        }
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    /// WinSnap has no Dock icon, so it must activate itself for a dialog to appear in front.
    @discardableResult
    private func present(_ alert: NSAlert) -> NSApplication.ModalResponse {
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal()
    }
}
