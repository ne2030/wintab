import AppKit
import SwiftUI

class AppDelegate: NSObject, NSApplicationDelegate {
    let hotkeyService = HotkeyService()
    let viewModel = OverlayViewModel()
    private var statusItem: NSStatusItem!
    private var permissionTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.accessory)

        setupMenuBar()

        hotkeyService.delegate = self
        hotkeyService.start()

        viewModel.onOverlayDismissed = { [weak self] in
            self?.hotkeyService.resetState()
        }

        // Auto-open permissions guide only if Accessibility is not granted
        if !PermissionService.shared.isAccessibilityGranted {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.openSettings()
            }
            // Poll until accessibility is granted, then re-register hotkey
            startPermissionPolling()
        }

        // Pre-capture thumbnails when user switches between apps
        viewModel.startThumbnailMonitoring()

        print("[WinTab] App launched, hotkey registered")
    }

    // MARK: - Permission Polling

    private func startPermissionPolling() {
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] timer in
            if PermissionService.shared.isAccessibilityGranted {
                timer.invalidate()
                self?.permissionTimer = nil
                // Re-register hotkey and monitors now that we have permission
                self?.hotkeyService.stop()
                self?.hotkeyService.start()
                print("[WinTab] Accessibility granted, hotkey re-registered")
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotkeyService.stop()
        print("[WinTab] App terminating")
    }

    // MARK: - Menu Bar

    private func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "rectangle.3.group", accessibilityDescription: "WinTab")
        }

        let menu = NSMenu()

        let titleItem = NSMenuItem(title: "WinTab", action: nil, keyEquivalent: "")
        titleItem.isEnabled = false
        menu.addItem(titleItem)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "Settings...", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit WinTab", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    private var settingsWindow: NSWindow?

    @objc private func openSettings() {
        NSApp.setActivationPolicy(.regular)

        // Always create a fresh window (previous one was nil'd in windowWillClose).
        if settingsWindow == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 450, height: 300),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            window.title = "WinTab Settings"
            window.contentView = NSHostingView(rootView: SettingsView())
            window.isReleasedWhenClosed = false
            window.delegate = self
            settingsWindow = window
        }

        guard let window = settingsWindow else { return }

        // Temporarily float the window above all others so it stays visible
        // even while macOS transitions focus back to the previously active app
        // after the status-bar menu dismisses.
        window.level = .floating
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()

        // After policy propagation + menu dismissal, properly activate
        // and drop back to normal window level.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
            window.level = .normal
        }
    }

    @objc private func quitApp() {
        NSApplication.shared.terminate(nil)
    }
}

extension AppDelegate: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        guard (notification.object as? NSWindow) === settingsWindow else { return }
        // Release the closed window so openSettings() creates a fresh one.
        settingsWindow = nil
        // Return to accessory mode (no Dock icon) when Settings closes.
        NSApp.setActivationPolicy(.accessory)
    }
}

extension AppDelegate: HotkeyServiceDelegate {
    func hotkeyServiceDidActivate(_ service: HotkeyService) {
        let count = viewModel.showOverlay()
        service.windowCount = count
    }

    func hotkeyServiceDidCycleNext(_ service: HotkeyService) {
        viewModel.cycleNext()
    }

    func hotkeyServiceDidDismiss(_ service: HotkeyService, selectedIndex: Int) {
        viewModel.dismissWithSelection()
    }

    func hotkeyServiceDidCancel(_ service: HotkeyService) {
        viewModel.dismissWithoutSelection()
    }

    func hotkeyServiceDidSelectIndex(_ service: HotkeyService, index: Int) {
        viewModel.selectAndDismiss(at: index)
    }

    func hotkeyServiceDidMoveSelection(_ service: HotkeyService, direction: HotkeyService.Direction) {
        viewModel.moveSelection(direction)
    }

    func hotkeyServiceDidRequestRename(_ service: HotkeyService) {
        viewModel.startRename()
    }
}
