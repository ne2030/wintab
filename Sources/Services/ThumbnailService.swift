import AppKit
import ScreenCaptureKit

final class ThumbnailService {
    private var cache: [CGWindowID: CachedThumbnail] = [:]
    private let maxThumbnailSize = CGSize(width: 400, height: 300)
    /// Thumbnails older than this are re-captured (window content may have changed)
    private let cacheMaxAge: TimeInterval = 5.0
    private let cacheCountLimit = 30

    /// Wraps NSImage with a timestamp for time-based invalidation
    private struct CachedThumbnail {
        let image: NSImage
        let capturedAt: Date
        init(image: NSImage) {
            self.image = image
            self.capturedAt = Date()
        }
    }

    // MARK: - Background pre-capture on app activation

    /// Start observing app activations to pre-capture the frontmost window.
    /// Call once at app launch.
    func startMonitoring() {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.bundleIdentifier != Bundle.main.bundleIdentifier else { return }
            let pid = app.processIdentifier
            Task { await self?.preCaptureWindow(for: pid) }
        }
    }

    /// Capture the topmost window of a recently-activated app.
    private func preCaptureWindow(for pid: pid_t) async {
        guard let windowList = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return }

        for entry in windowList {
            guard let windowPID = entry[kCGWindowOwnerPID as String] as? pid_t, windowPID == pid,
                  let layer = entry[kCGWindowLayer as String] as? Int, layer == 0,
                  let windowID = entry[kCGWindowNumber as String] as? CGWindowID,
                  let boundsDict = entry[kCGWindowBounds as String] as? [String: Any],
                  let width = boundsDict["Width"] as? CGFloat,
                  let height = boundsDict["Height"] as? CGFloat,
                  width > 1 && height > 1 else { continue }

            let ownerName = entry[kCGWindowOwnerName as String] as? String ?? ""
            let title = entry[kCGWindowName as String] as? String ?? ""

            let window = WindowInfo(
                id: windowID, ownerName: ownerName, ownerPID: pid,
                bundleID: nil, title: title, bounds: CGRect(x: 0, y: 0, width: width, height: height),
                isMinimized: false, isOnScreen: true
            )
            if let image = await captureWindow(window) {
                cache[windowID] = CachedThumbnail(image: image)
            }
            return  // only the frontmost window
        }
    }

    // MARK: - Bulk capture

    /// Capture thumbnails for all windows in parallel
    func captureThumbnails(for windows: [WindowInfo]) async -> [CGWindowID: NSImage] {
        var results: [CGWindowID: NSImage] = [:]

        // Check cache first — use cached if fresh enough
        let now = Date()
        var uncached: [WindowInfo] = []
        for window in windows {
            if let cached = cache[window.id],
               now.timeIntervalSince(cached.capturedAt) < cacheMaxAge {
                results[window.id] = cached.image
            } else {
                uncached.append(window)
            }
        }

        // Capture uncached in parallel
        await withTaskGroup(of: (CGWindowID, NSImage?).self) { group in
            for window in uncached {
                group.addTask { [self] in
                    let image = await self.captureWindow(window)
                    return (window.id, image)
                }
            }

            for await (windowID, image) in group {
                if let image = image {
                    results[windowID] = image
                    cache[windowID] = CachedThumbnail(image: image)
                }
            }
        }

        // Evict oldest entries if over limit
        if cache.count > cacheCountLimit {
            let sorted = cache.sorted { $0.value.capturedAt < $1.value.capturedAt }
            for entry in sorted.prefix(cache.count - cacheCountLimit) {
                cache.removeValue(forKey: entry.key)
            }
        }

        return results
    }

    /// Capture a single window thumbnail
    private func captureWindow(_ window: WindowInfo) async -> NSImage? {
        if #available(macOS 14.4, *) {
            return await captureWithScreenCaptureKit(window)
        } else {
            return await captureWithCGWindowList(window)
        }
    }

    // MARK: - macOS 14.4+: ScreenCaptureKit

    @available(macOS 14.4, *)
    private func captureWithScreenCaptureKit(_ window: WindowInfo) async -> NSImage? {
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
            guard let scWindow = content.windows.first(where: { $0.windowID == window.id }) else {
                return await captureWithCGWindowList(window) // fallback
            }

            let filter = SCContentFilter(desktopIndependentWindow: scWindow)
            let config = SCStreamConfiguration()
            config.width = Int(maxThumbnailSize.width)
            config.height = Int(maxThumbnailSize.height)
            config.scalesToFit = true
            config.showsCursor = false

            let image = try await SCScreenshotManager.captureImage(
                contentFilter: filter,
                configuration: config
            )
            return NSImage(cgImage: image, size: maxThumbnailSize)
        } catch {
            // Fallback to CGWindowList on failure
            return await captureWithCGWindowList(window)
        }
    }

    // MARK: - Fallback: CGWindowListCreateImage

    private func captureWithCGWindowList(_ window: WindowInfo) async -> NSImage? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInteractive).async {
                guard let cgImage = CGWindowListCreateImage(
                    .null,
                    .optionIncludingWindow,
                    window.id,
                    [.boundsIgnoreFraming]
                ) else {
                    continuation.resume(returning: nil)
                    return
                }
                let image = NSImage(cgImage: cgImage, size: self.maxThumbnailSize)
                continuation.resume(returning: image)
            }
        }
    }

    /// Return a cached thumbnail regardless of age. Returns nil only if
    /// the window has never been captured. Used for instant overlay display
    /// before fresh thumbnails arrive.
    func cachedThumbnail(for windowID: CGWindowID) -> NSImage? {
        return cache[windowID]?.image
    }

    /// Get app icon as fallback when capture fails
    func appIcon(for window: WindowInfo) -> NSImage? {
        guard let app = NSRunningApplication(processIdentifier: window.ownerPID) else { return nil }
        return app.icon
    }

    /// Clear the cache (call when overlay dismisses)
    func clearCache() {
        cache.removeAll()
    }
}
