import AppKit
import SwiftUI

@MainActor
public final class MenuBarManager: NSObject, NSMenuDelegate, NSWindowDelegate {
    public static let shared = MenuBarManager()

    private var statusItem: NSStatusItem?
    public weak var mainWindow: NSWindow?
    private var openMainWindowAction: (() -> Void)?
    private var openSettingsWindowAction: (() -> Void)?

    private override init() {
        super.init()
    }

    public func setupStatusBarItem() {
        let isEnabled = UserDefaults.standard.object(forKey: "showMenuBarIcon") as? Bool ?? true
        if isEnabled {
            if statusItem == nil {
                let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
                if let button = item.button {
                    if let image = NSImage(systemSymbolName: "arrow.down.circle", accessibilityDescription: "IDMac") {
                        let config = NSImage.SymbolConfiguration(pointSize: 15.5, weight: .regular)
                        let scaledImage = image.withSymbolConfiguration(config) ?? image
                        scaledImage.isTemplate = true
                        let originalSize = scaledImage.size
                        scaledImage.size = NSSize(width: originalSize.width * 1.10, height: originalSize.height * 1.10)
                        button.image = scaledImage
                        button.imagePosition = .imageOnly
                    }
                    button.target = self
                    button.action = #selector(statusBarButtonClicked(_:))
                    button.sendAction(on: [.leftMouseUp, .rightMouseUp])

                    let contextMenu = NSMenu()
                    contextMenu.delegate = self
                    button.menu = contextMenu
                }
                statusItem = item
            }
        } else {
            if let item = statusItem {
                NSStatusBar.system.removeStatusItem(item)
                statusItem = nil
            }
            // Ensure Dock icon is visible if menu bar icon is removed
            NSApp.setActivationPolicy(.regular)
        }
    }

    @objc private func statusBarButtonClicked(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else {
            showMainWindow()
            return
        }

        if event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            if let menu = sender.menu {
                menu.removeAllItems()
                populateMenu(menu)
                menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + 4), in: sender)
            }
        } else {
            showMainWindow()
        }
    }

    public func registerMainWindow(_ window: NSWindow) {
        guard !(window is NSPanel) else { return }
        if self.mainWindow !== window {
            self.mainWindow = window
            window.delegate = self
        }
    }

    public func registerOpenMainWindow(_ action: @escaping () -> Void) {
        self.openMainWindowAction = action
    }

    public func registerOpenSettings(_ action: @escaping () -> Void) {
        self.openSettingsWindowAction = action
    }

    // MARK: - NSMenuDelegate
    public func menuWillOpen(_ menu: NSMenu) {
        menu.removeAllItems()
        populateMenu(menu)
    }

    private func populateMenu(_ menu: NSMenu) {
        let (activeCount, totalSpeed) = DownloadCoordinator.shared.getActiveDownloadStats()

        // Status Header Item
        let statusTitle: String
        if activeCount > 0 {
            let speedStr = ByteCountFormatter.string(fromByteCount: Int64(totalSpeed), countStyle: .file)
            statusTitle = "IDMac: Downloading (\(activeCount)) • \(speedStr)/s"
        } else {
            statusTitle = "IDMac: Idle"
        }

        let headerItem = NSMenuItem(title: statusTitle, action: nil, keyEquivalent: "")
        headerItem.isEnabled = false
        menu.addItem(headerItem)

        menu.addItem(NSMenuItem.separator())

        // Show Main Window
        let showItem = NSMenuItem(title: "Show IDMac", action: #selector(showMainWindowAction), keyEquivalent: "")
        showItem.target = self
        menu.addItem(showItem)

        // Add URL
        let addItem = NSMenuItem(title: "Add Download URL…", action: #selector(addDownloadAction), keyEquivalent: "n")
        addItem.keyEquivalentModifierMask = [.command]
        addItem.target = self
        menu.addItem(addItem)

        menu.addItem(NSMenuItem.separator())

        // Resume All / Pause All
        let resumeItem = NSMenuItem(title: "Resume All", action: #selector(resumeAllAction), keyEquivalent: "")
        resumeItem.target = self
        menu.addItem(resumeItem)

        let pauseItem = NSMenuItem(title: "Pause All", action: #selector(pauseAllAction), keyEquivalent: "")
        pauseItem.target = self
        pauseItem.isEnabled = activeCount > 0
        menu.addItem(pauseItem)

        menu.addItem(NSMenuItem.separator())

        // Settings
        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openSettingsAction), keyEquivalent: ",")
        settingsItem.keyEquivalentModifierMask = [.command]
        settingsItem.target = self
        menu.addItem(settingsItem)

        // Check for updates
        let updateItem = NSMenuItem(title: "Check for Updates…", action: #selector(checkUpdatesAction), keyEquivalent: "")
        updateItem.target = self
        menu.addItem(updateItem)

        menu.addItem(NSMenuItem.separator())

        // Quit
        let quitItem = NSMenuItem(title: "Quit IDMac", action: #selector(quitAction), keyEquivalent: "q")
        quitItem.keyEquivalentModifierMask = [.command]
        quitItem.target = self
        menu.addItem(quitItem)
    }

    // MARK: - Actions
    @objc public func showMainWindowAction() {
        showMainWindow()
    }

    public func showMainWindow() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        if let window = mainWindow {
            presentWindow(window)
        } else if let window = NSApp.windows.first(where: {
            !($0 is NSPanel) && ($0.identifier?.rawValue == "main" || $0.identifier?.rawValue.hasPrefix("main-") == true)
        }) {
            mainWindow = window
            window.delegate = self
            presentWindow(window)
        } else if let openMainWindowAction {
            openMainWindowAction()
        }
    }

    public func handleReopen() -> Bool {
        if mainWindow != nil {
            showMainWindow()
            return false
        }
        return true
    }

    public func shouldTerminateAfterLastWindowClosed() -> Bool {
        let keepInMenuBar = UserDefaults.standard.object(forKey: "keepRunningInMenuBar") as? Bool ?? true
        let menuBarEnabled = UserDefaults.standard.object(forKey: "showMenuBarIcon") as? Bool ?? true
        return !(keepInMenuBar && menuBarEnabled)
    }

    private func presentWindow(_ window: NSWindow) {
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    @objc public func addDownloadAction() {
        showMainWindow()
        DownloadCoordinator.shared.isAddingDownloadSheetPresented = true
    }

    @objc public func resumeAllAction() {
        DownloadCoordinator.shared.resumeAllDownloads()
    }

    @objc public func pauseAllAction() {
        DownloadCoordinator.shared.pauseAllDownloads()
    }

    @objc public func openSettingsAction() {
        NSApp.activate(ignoringOtherApps: true)
        if let openSettingsWindowAction {
            openSettingsWindowAction()
        } else {
            NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        }
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            for window in NSApp.windows where window !== self.mainWindow && !(window is NSPanel) && window.isVisible {
                window.makeKeyAndOrderFront(nil)
                window.orderFrontRegardless()
            }
        }
    }

    @objc public func checkUpdatesAction() {
        AboutWindowController.shared.show()
        Task {
            await UpdateManager.shared.checkForUpdates(manual: true)
        }
    }

    @objc public func quitAction() {
        NSApp.terminate(nil)
    }

    // MARK: - Window Close & Dock Visibility Management
    public func handleWindowShouldClose(_ window: NSWindow) -> Bool {
        guard window === mainWindow else { return true }

        let keepInMenuBar = UserDefaults.standard.object(forKey: "keepRunningInMenuBar") as? Bool ?? true
        let hideDock = UserDefaults.standard.object(forKey: "hideDockIconWhenClosed") as? Bool ?? true
        let menuBarEnabled = UserDefaults.standard.object(forKey: "showMenuBarIcon") as? Bool ?? true

        if keepInMenuBar && menuBarEnabled {
            window.orderOut(nil)
            if hideDock {
                NSApp.setActivationPolicy(.accessory)
            }
            return false
        }

        return true
    }

    // MARK: - NSWindowDelegate
    public func windowShouldClose(_ sender: NSWindow) -> Bool {
        return handleWindowShouldClose(sender)
    }

    public func windowWillClose(_ notification: Notification) {
        if let window = notification.object as? NSWindow, window === mainWindow {
            mainWindow = nil
        }
    }
}

