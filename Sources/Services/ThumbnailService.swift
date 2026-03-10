import AppKit
import ScreenCaptureKit

final class ThumbnailService {
    private let cache = NSCache<NSNumber, CachedThumbnail>()
    private let maxThumbnailSize = CGSize(width: 400, height: 300)
    /// Thumbnails older than this are re-captured (window content may have changed)
    private let cacheMaxAge: TimeInterval = 5.0

    /// Wraps NSImage with a timestamp for time-based invalidation
    private class CachedThumbnail: NSObject {
        let image: NSImage
        let capturedAt: Date
        init(image: NSImage) {
            self.image = image
            self.capturedAt = Date()
        }
    }

    init() {
        cache.countLimit = 20
    }

    /// Capture thumbnails for all windows in parallel
    func captureThumbnails(for windows: [WindowInfo]) async -> [CGWindowID: NSImage] {
        var results: [CGWindowID: NSImage] = [:]

        // Check cache first — use cached if fresh enough
        let now = Date()
        var uncached: [WindowInfo] = []
        for window in windows {
            let key = NSNumber(value: window.id)
            if let cached = cache.object(forKey: key),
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
                    cache.setObject(CachedThumbnail(image: image), forKey: NSNumber(value: windowID))
                }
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
            config.width = Int(maxThumbnailSize.width) * 2  // Retina
            config.height = Int(maxThumbnailSize.height) * 2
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
                    [.bestResolution, .boundsIgnoreFraming]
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
        let key = NSNumber(value: windowID)
        return cache.object(forKey: key)?.image
    }

    /// Get app icon as fallback when capture fails
    func appIcon(for window: WindowInfo) -> NSImage? {
        guard let app = NSRunningApplication(processIdentifier: window.ownerPID) else { return nil }
        return app.icon
    }

    /// Clear the cache (call when overlay dismisses)
    func clearCache() {
        cache.removeAllObjects()
    }
}
