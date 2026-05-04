import SwiftUI
import AppKit

class MenuBarService: NSObject {
    static let shared = MenuBarService()

    private var statusItem: NSStatusItem?
    private var menu: NSMenu?
    private var blinkTimer: Timer?
    private var blinkState = false

    func setup() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem?.button {
            button.image = nil
            button.title = "🦗"
        }

        rebuildMenu()
        statusItem?.menu = menu
        menu?.delegate = self
    }

    private func rebuildMenu() {
        menu = NSMenu()

        // Diagnostic status — updated live in menuWillOpen
        let statusItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        statusItem.isEnabled = false
        statusItem.tag = 999
        menu?.addItem(statusItem)

        menu?.addItem(NSMenuItem.separator())

        // Language quick-switch
        let langItem = NSMenuItem(title: languageLabel(), action: #selector(toggleLanguage), keyEquivalent: "")
        langItem.target = self
        menu?.addItem(langItem)

        menu?.addItem(NSMenuItem.separator())

        let testItem = NSMenuItem(title: "Start Dictation", action: #selector(startDictation), keyEquivalent: "")
        testItem.target = self
        menu?.addItem(testItem)

        menu?.addItem(NSMenuItem.separator())

        let settingsItem = NSMenuItem(title: "Settings...", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu?.addItem(settingsItem)

        let aboutItem = NSMenuItem(title: "About Il Grillo", action: #selector(openAbout), keyEquivalent: "")
        aboutItem.target = self
        menu?.addItem(aboutItem)

        menu?.addItem(NSMenuItem.separator())

        menu?.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        menu?.delegate = self
    }

    private func languageLabel() -> String {
        let lang = AppSettings.shared.language
        return lang == "en" ? "🇺🇸 English — Switch to Español" : "🇨🇱 Español — Switch to English"
    }

    @objc private func toggleLanguage() {
        Task { @MainActor in
            DictationController.shared.toggleLanguage()
            await MainActor.run {
                self.rebuildMenu()
                self.statusItem?.menu = self.menu
            }
        }
    }

    @objc private func startDictation() {
        Task { @MainActor in
            DictationController.shared.startDictation()
        }
    }

    @objc private func openSettings() {
        SettingsPanel.shared.show()
    }

    @objc private func openAbout() {
        AboutPanel.shared.show()
    }

    func updateIcon(state: MenuBarState) {
        blinkTimer?.invalidate()
        blinkTimer = nil
        blinkState = false

        guard let button = statusItem?.button else { return }

        switch state {
        case .idle:
            button.title = "🦗"
        case .recording:
            button.title = "🦗 🟢"
            blinkTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
                guard let self, let btn = self.statusItem?.button else { return }
                self.blinkState.toggle()
                btn.title = self.blinkState ? "🦗" : "🦗 🟢"
            }
        case .processing:
            button.title = "🦗 🟡"
            blinkTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
                guard let self, let btn = self.statusItem?.button else { return }
                self.blinkState.toggle()
                btn.title = self.blinkState ? "🦗" : "🦗 🟡"
            }
        }
    }
}

enum MenuBarState: String {
    case idle
    case recording
    case processing
}

extension MenuBarService: NSMenuDelegate {
    func menuWillOpen(_ menu: NSMenu) {
        let tap = GlobalHotkeyService.shared.isActive
        if let item = menu.item(withTag: 999) {
            item.title = tap ? "✅ Hotkey active" : "⚠️ Hotkey inactive — check Accessibility"
        }
        // Refresh language label
        if let langItem = menu.items.first(where: { $0.action == #selector(toggleLanguage) }) {
            langItem.title = languageLabel()
        }
    }
}

// MARK: - Settings Panel

class SettingsPanel: NSObject {
    static let shared = SettingsPanel()

    private var window: NSWindow?

    func show() {
        if window == nil {
            let hostingController = NSHostingController(rootView: SettingsView())
            let newWindow = NSWindow(contentViewController: hostingController)
            newWindow.title = "Il Grillo Settings"
            newWindow.setContentSize(NSSize(width: 540, height: 440))
            newWindow.styleMask = [.titled, .closable, .miniaturizable]
            newWindow.center()
            newWindow.isReleasedWhenClosed = false
            newWindow.delegate = self
            window = newWindow
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.orderFrontRegardless()
    }
}

extension SettingsPanel: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        window = nil
    }
}

// MARK: - About Panel

class AboutPanel: NSObject {
    static let shared = AboutPanel()

    private var window: NSWindow?

    func show() {
        if window == nil {
            let hostingController = NSHostingController(rootView: AboutView())
            let newWindow = NSWindow(contentViewController: hostingController)
            newWindow.title = "About Il Grillo"
            newWindow.setContentSize(NSSize(width: 320, height: 400))
            newWindow.styleMask = [.titled, .closable]
            newWindow.center()
            newWindow.isReleasedWhenClosed = false
            newWindow.delegate = self
            window = newWindow
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.orderFrontRegardless()
    }
}

extension AboutPanel: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        window = nil
    }
}