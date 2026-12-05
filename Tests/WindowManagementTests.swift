import AppKit

// Run: swiftc -parse-as-library $(find Sources -name '*.swift' ! -path 'Sources/App/IDMacApp.swift') Tests/WindowManagementTests.swift -o /tmp/idmac_window_tests && /tmp/idmac_window_tests

private func check(_ condition: Bool, _ message: String) {
    if !condition {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
@MainActor
struct WindowManagementTests {
    static func main() {
        _ = NSApplication.shared

        let defaults = UserDefaults.standard
        let savedKeep = defaults.object(forKey: "keepRunningInMenuBar")
        let savedHide = defaults.object(forKey: "hideDockIconWhenClosed")
        let savedMenu = defaults.object(forKey: "showMenuBarIcon")
        defer {
            if let savedKeep { defaults.set(savedKeep, forKey: "keepRunningInMenuBar") } else { defaults.removeObject(forKey: "keepRunningInMenuBar") }
            if let savedHide { defaults.set(savedHide, forKey: "hideDockIconWhenClosed") } else { defaults.removeObject(forKey: "hideDockIconWhenClosed") }
            if let savedMenu { defaults.set(savedMenu, forKey: "showMenuBarIcon") } else { defaults.removeObject(forKey: "showMenuBarIcon") }
        }

        defaults.set(true, forKey: "keepRunningInMenuBar")
        defaults.set(true, forKey: "hideDockIconWhenClosed")
        defaults.set(true, forKey: "showMenuBarIcon")

        let manager = MenuBarManager.shared
        var openActionCount = 0
        manager.registerOpenMainWindow {
            openActionCount += 1
        }
        var openSettingsCount = 0
        manager.registerOpenSettings {
            openSettingsCount += 1
        }

        let window = NSWindow(
            contentRect: NSRect(x: 100, y: 100, width: 800, height: 500),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        manager.registerMainWindow(window)
        window.makeKeyAndOrderFront(nil)

        // 1. Reopen while window is already open brings it forward without allowing a second window
        check(manager.handleReopen() == false, "handleReopen should return false while mainWindow exists")
        check(openActionCount == 0, "openMainWindowAction should not fire when mainWindow exists")

        // 2. Minimized window is deminiaturized on reopen and does not allow a second window
        window.miniaturize(nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        check(window.isMiniaturized, "window should be miniaturized before reopen check")
        check(manager.handleReopen() == false, "handleReopen should return false while mainWindow is miniaturized")
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        check(!window.isMiniaturized, "showMainWindow should deminiaturize minimized window")
        check(window.isVisible, "deminiaturized window should be visible")

        // 3. Closing to menu bar hides window but preserves mainWindow; Settings does not reopen mainWindow
        check(manager.handleWindowShouldClose(window) == false, "windowShouldClose should return false when keepRunningInMenuBar is true")
        check(!window.isVisible, "window should be hidden after orderOut")
        manager.openSettingsAction()
        check(openSettingsCount == 1, "openSettingsAction should invoke openSettingsWindowAction")
        check(!window.isVisible, "openSettingsAction should not reveal hidden mainWindow")
        check(openActionCount == 0, "openSettingsAction should not invoke openMainWindowAction")
        check(manager.mainWindow === window, "mainWindow should remain registered while hidden in menu bar")
        check(!manager.shouldTerminateAfterLastWindowClosed(), "app should not terminate after window close when running in menu bar")
        check(manager.handleReopen() == false, "handleReopen should return false when hidden mainWindow exists")
        check(window.isVisible, "hidden window should become visible again on reopen")

        // 4. Genuine close (keepRunningInMenuBar = false) clears mainWindow on close and delegates reopen / open action
        defaults.set(false, forKey: "keepRunningInMenuBar")
        check(manager.handleWindowShouldClose(window) == true, "windowShouldClose should return true when keepRunningInMenuBar is false")
        check(manager.shouldTerminateAfterLastWindowClosed(), "shouldTerminateAfterLastWindowClosed should be true when keepRunningInMenuBar is false")
        window.close()
        check(manager.mainWindow == nil, "windowWillClose should clear mainWindow")
        check(manager.handleReopen() == true, "handleReopen should return true when no mainWindow exists")
        manager.showMainWindow()
        check(openActionCount == 1, "showMainWindow should call openMainWindowAction when mainWindow is nil")

        print("ALL WINDOW MANAGEMENT TESTS PASSED")
    }
}
