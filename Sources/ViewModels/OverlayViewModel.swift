import AppKit
import SwiftUI
import Combine

class OverlayViewModel: ObservableObject {
    @Published var windows: [WindowInfo] = []
    @Published var selectedIndex: Int = 0
    @Published var isVisible: Bool = false
    @Published var isRenaming: Bool = false
    @Published var renameText: String = ""
    @Published var currentAppName: String?

    /// Called when the overlay is dismissed by user interaction (click, etc.)
    /// so the hotkey service can reset its state.
    var onOverlayDismissed: (() -> Void)?

    private let windowDiscovery = WindowDiscoveryService()
    private let windowFocus = WindowFocusService()
    private let thumbnailService = ThumbnailService()
    private let namingEngine = WindowNamingEngine.shared
    private let memoryStore = MemoryStore.shared
    private var overlayWindow: OverlayWindow?
    private var toastWindow: OverlayWindow?

    /// Returns discovered window count (0 means toast was shown or no windows).
    @discardableResult
    func showOverlay() -> Int {
        var discovered = windowDiscovery.discoverWindows()

        currentAppName = NSWorkspace.shared.frontmostApplication?.localizedName

        if discovered.count <= 1 {
            showToast()
            return 0
        }

        // Register session keys and apply naming
        for i in discovered.indices {
            let key = namingEngine.persistentKey(for: discovered[i])
            memoryStore.registerSession(windowID: discovered[i].id, persistentKey: key)
            discovered[i].contextName = namingEngine.displayName(for: discovered[i])
        }

        // Sort by lastUsed (most recent first)
        discovered.sort { a, b in
            let keyA = namingEngine.persistentKey(for: a)
            let keyB = namingEngine.persistentKey(for: b)
            let dateA = memoryStore.lastUsed(forKey: keyA) ?? .distantPast
            let dateB = memoryStore.lastUsed(forKey: keyB) ?? .distantPast
            return dateA > dateB
        }

        let count = discovered.count

        // Populate with cached thumbnails (any age) or app icons for instant display
        for i in discovered.indices {
            if let cached = thumbnailService.cachedThumbnail(for: discovered[i].id) {
                discovered[i].thumbnail = cached
            } else {
                discovered[i].thumbnail = thumbnailService.appIcon(for: discovered[i])
            }
        }

        // Set windows immediately so HotkeyService can navigate
        windows = discovered
        selectedIndex = 0
        isVisible = true

        // Show panel immediately with stale/icon thumbnails
        let screen = screenForFrontmostApp() ?? NSScreen.main ?? NSScreen.screens.first!
        let screenFrame = screen.visibleFrame
        let columns = count >= 5 ? 3 : 2
        let rows = Int(ceil(Double(count) / Double(columns)))

        let cardHeight: CGFloat = 170
        let headerHeight: CGFloat = 50
        let verticalPadding: CGFloat = 40
        let height: CGFloat = min(
            headerHeight + cardHeight * CGFloat(rows) + verticalPadding,
            screenFrame.height * 0.85
        )
        let width: CGFloat = min(600, screenFrame.width * 0.5)
        let x = screenFrame.midX - width / 2
        let y = screenFrame.midY - height / 2

        let panel = OverlayWindow(contentRect: NSRect(x: x, y: y, width: width, height: height))
        let hostView = FirstMouseHostingView(rootView: OverlayView(viewModel: self))
        panel.contentView = hostView
        panel.orderFrontRegardless()  // Path A: no makeKey()
        self.overlayWindow = panel

        // Refresh thumbnails in the background — SwiftUI will re-render automatically
        Task { @MainActor in
            let freshThumbnails = await thumbnailService.captureThumbnails(for: discovered)
            guard self.isVisible else { return }  // user may have dismissed during capture
            for i in self.windows.indices {
                if let thumb = freshThumbnails[self.windows[i].id] {
                    self.windows[i].thumbnail = thumb
                }
            }
        }

        return count
    }

    func hideOverlay() {
        // Order out the window FIRST to remove it from the display cycle,
        // BEFORE clearing state. Otherwise SwiftUI re-evaluates the body
        // while the window is still in an active layout pass, causing
        // an NSException in _postWindowNeedsUpdateConstraints.
        let panel = overlayWindow
        overlayWindow = nil
        panel?.contentView = nil   // detach NSHostingView before orderOut
        panel?.orderOut(nil)

        isVisible = false
        windows = []

        // Notify hotkey service so it can reset state (e.g. when dismissed
        // by mouse click while modifier key is still held).
        onOverlayDismissed?()
    }

    func cycleNext() {
        guard !windows.isEmpty else { return }
        selectedIndex = (selectedIndex + 1) % windows.count
    }

    func moveSelection(_ direction: HotkeyService.Direction) {
        guard !windows.isEmpty else { return }
        let columns = windows.count >= 5 ? 3 : 2

        switch direction {
        case .left:
            selectedIndex = (selectedIndex - 1 + windows.count) % windows.count
        case .right:
            selectedIndex = (selectedIndex + 1) % windows.count
        case .up:
            selectedIndex = (selectedIndex - columns + windows.count) % windows.count
        case .down:
            selectedIndex = (selectedIndex + columns) % windows.count
        }
    }

    func selectAndDismiss(at index: Int) {
        guard index >= 0 && index < windows.count else { return }
        selectedIndex = index
        let window = windows[index]
        // Record usage so sorting reflects this selection next time
        let key = namingEngine.persistentKey(for: window)
        memoryStore.recordUsage(forKey: key, bundleID: window.bundleID ?? window.ownerName, normalizedTitle: window.contextName ?? window.title)
        hideOverlay()
        windowFocus.focusWindow(window)
    }

    func dismissWithSelection() {
        guard !windows.isEmpty, selectedIndex < windows.count else {
            hideOverlay()
            return
        }
        let window = windows[selectedIndex]
        // Record usage for sorting
        let key = namingEngine.persistentKey(for: window)
        memoryStore.recordUsage(forKey: key, bundleID: window.bundleID ?? window.ownerName, normalizedTitle: window.contextName ?? window.title)
        hideOverlay()
        windowFocus.focusWindow(window)
    }

    func dismissWithoutSelection() {
        hideOverlay()
    }

    // MARK: - Rename

    func startRename() {
        guard !windows.isEmpty, selectedIndex < windows.count else { return }
        renameText = windows[selectedIndex].displayName
        isRenaming = true
    }

    func commitRename() {
        guard isRenaming, !windows.isEmpty, selectedIndex < windows.count else {
            isRenaming = false
            return
        }
        let window = windows[selectedIndex]
        let key = namingEngine.persistentKey(for: window)
        let alias = renameText.trimmingCharacters(in: .whitespaces)
        memoryStore.setAlias(alias.isEmpty ? nil : alias, forKey: key)
        if !alias.isEmpty {
            windows[selectedIndex].contextName = alias
        }
        isRenaming = false
    }

    func cancelRename() {
        isRenaming = false
        renameText = ""
    }

    // MARK: - Toast

    private func showToast() {
        let screen = NSScreen.main ?? NSScreen.screens.first!
        let screenFrame = screen.visibleFrame
        let width: CGFloat = 220
        let height: CGFloat = 50
        let x = screenFrame.midX - width / 2
        let y = screenFrame.midY - height / 2

        let panel = OverlayWindow(contentRect: NSRect(x: x, y: y, width: width, height: height))
        let hostView = NSHostingView(rootView: ToastView())
        panel.contentView = hostView
        panel.orderFrontRegardless()
        toastWindow = panel

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.toastWindow?.orderOut(nil)
            self?.toastWindow = nil
        }
    }

    // MARK: - Multi-display

    private func screenForFrontmostApp() -> NSScreen? {
        guard let frontApp = NSWorkspace.shared.frontmostApplication else { return nil }
        let axApp = AXUIElementCreateApplication(frontApp.processIdentifier)

        var focusedWindowRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXFocusedWindowAttribute as CFString, &focusedWindowRef) == .success else {
            return nil
        }

        // CFTypeRef → AXUIElement: verify CFTypeID before cast
        guard CFGetTypeID(focusedWindowRef!) == AXUIElementGetTypeID() else { return nil }
        let focusedWindow = unsafeBitCast(focusedWindowRef, to: AXUIElement.self)

        var positionRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(focusedWindow, kAXPositionAttribute as CFString, &positionRef) == .success,
              let posRef = positionRef,
              CFGetTypeID(posRef) == AXValueGetTypeID() else {
            return nil
        }
        var position = CGPoint.zero
        guard AXValueGetValue(unsafeBitCast(posRef, to: AXValue.self), .cgPoint, &position) else { return nil }

        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(focusedWindow, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let szRef = sizeRef,
              CFGetTypeID(szRef) == AXValueGetTypeID() else {
            return nil
        }
        var size = CGSize.zero
        guard AXValueGetValue(unsafeBitCast(szRef, to: AXValue.self), .cgSize, &size) else { return nil }

        let center = CGPoint(x: position.x + size.width / 2, y: position.y + size.height / 2)

        return NSScreen.screens.first { screen in
            screen.frame.contains(center)
        }
    }
}
