import AppKit
import ApplicationServices

final class WindowFocusService {

    func focusWindow(_ window: WindowInfo) {
        let axApp = AXUIElementCreateApplication(window.ownerPID)

        var windowsRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &windowsRef) == .success,
              let axWindows = windowsRef as? [AXUIElement] else {
            return
        }

        // Find matching AX window by title
        for axWindow in axWindows {
            var titleRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(axWindow, kAXTitleAttribute as CFString, &titleRef) == .success,
               let title = titleRef as? String, title == window.title {

                // Unminimize if needed
                if window.isMinimized {
                    AXUIElementSetAttributeValue(axWindow, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
                }

                // Raise the window
                AXUIElementPerformAction(axWindow, kAXRaiseAction as CFString)

                // Set as main window
                AXUIElementSetAttributeValue(axWindow, kAXMainAttribute as CFString, kCFBooleanTrue)

                // Activate the owning application
                if let app = NSRunningApplication(processIdentifier: window.ownerPID) {
                    app.activate()
                }

                return
            }
        }
    }
}
