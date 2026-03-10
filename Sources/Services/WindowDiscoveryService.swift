import AppKit
import ApplicationServices

final class WindowDiscoveryService {

    func discoverWindows() -> [WindowInfo] {
        guard let frontApp = NSWorkspace.shared.frontmostApplication else { return [] }
        let pid = frontApp.processIdentifier
        let bundleID = frontApp.bundleIdentifier

        // Get AX windows first — these are the real user-visible windows
        let axWindowInfo = getAXWindowInfo(pid: pid)
        let axTitles = axWindowInfo.titles
        let minimizedTitles = axWindowInfo.minimized

        // Get ALL windows from CGWindowList (including minimized)
        guard let windowList = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] else {
            return []
        }

        var results: [WindowInfo] = []
        var seenTitles: Set<String> = []

        for entry in windowList {
            guard let windowPID = entry[kCGWindowOwnerPID as String] as? pid_t,
                  windowPID == pid else { continue }

            guard let layer = entry[kCGWindowLayer as String] as? Int,
                  layer == 0 else { continue }

            guard let windowID = entry[kCGWindowNumber as String] as? CGWindowID else { continue }

            guard let boundsDict = entry[kCGWindowBounds as String] as? [String: Any],
                  let x = boundsDict["X"] as? CGFloat,
                  let y = boundsDict["Y"] as? CGFloat,
                  let width = boundsDict["Width"] as? CGFloat,
                  let height = boundsDict["Height"] as? CGFloat else { continue }

            let bounds = CGRect(x: x, y: y, width: width, height: height)
            guard bounds.width > 1 && bounds.height > 1 else { continue }

            if let ownerName = entry[kCGWindowOwnerName as String] as? String,
               ["Window Server", "Dock", "SystemUIServer", "Control Center"].contains(ownerName) {
                continue
            }

            let title = entry[kCGWindowName as String] as? String ?? ""
            let ownerName = entry[kCGWindowOwnerName as String] as? String ?? ""
            let isOnScreen = entry[kCGWindowIsOnscreen as String] as? Bool ?? false

            // Skip windows not in AX window list (filters internal/helper windows like Arc PiP, sidebars)
            let isMinimized = minimizedTitles.contains(title)
            if !axTitles.contains(title) && !title.isEmpty {
                continue
            }

            // Skip empty-title windows that aren't on screen
            if title.isEmpty && !isOnScreen {
                continue
            }

            // Deduplicate: skip if we already have a window with this title
            if !title.isEmpty && seenTitles.contains(title) {
                continue
            }

            // Include: on-screen windows OR minimized windows
            guard isOnScreen || isMinimized else { continue }

            if !title.isEmpty {
                seenTitles.insert(title)
            }

            results.append(WindowInfo(
                id: windowID,
                ownerName: ownerName,
                ownerPID: pid,
                bundleID: bundleID,
                title: title,
                bounds: bounds,
                isMinimized: isMinimized,
                isOnScreen: isOnScreen
            ))
        }

        return results
    }

    private struct AXWindowResult {
        let titles: Set<String>      // All AX window titles (user-visible windows)
        let minimized: Set<String>   // Minimized window titles
    }

    /// Get window info from AXUIElement — these represent real user-visible windows.
    /// CGWindowList includes internal/helper windows (e.g. Arc PiP, sidebar panels),
    /// but AX windows only include windows the user can interact with.
    private func getAXWindowInfo(pid: pid_t) -> AXWindowResult {
        let axApp = AXUIElementCreateApplication(pid)
        var windowsRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &windowsRef) == .success,
              let axWindows = windowsRef as? [AXUIElement] else {
            return AXWindowResult(titles: [], minimized: [])
        }

        var titles: Set<String> = []
        var minimizedTitles: Set<String> = []

        for axWindow in axWindows {
            var titleRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(axWindow, kAXTitleAttribute as CFString, &titleRef) == .success,
               let title = titleRef as? String {
                titles.insert(title)

                var minimizedRef: CFTypeRef?
                if AXUIElementCopyAttributeValue(axWindow, kAXMinimizedAttribute as CFString, &minimizedRef) == .success,
                   let isMin = minimizedRef as? Bool, isMin {
                    minimizedTitles.insert(title)
                }
            }
        }

        return AXWindowResult(titles: titles, minimized: minimizedTitles)
    }
}
