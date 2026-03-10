import Foundation

final class WindowNamingEngine {
    static let shared = WindowNamingEngine()

    private let rules: [NamingRule] = [
        VSCodeNamingRule(),
        ZedNamingRule(),
        ObsidianNamingRule()
    ]

    /// Returns the best display name for a window
    func displayName(for window: WindowInfo) -> String {
        let persistentKey = persistentKey(for: window)

        // Priority 1: User alias
        if let alias = MemoryStore.shared.alias(forKey: persistentKey) {
            return alias
        }

        // Priority 2: Rule-based name
        if let bundleID = window.bundleID {
            for rule in rules {
                if rule.supportedBundleIDs.contains(bundleID),
                   let name = rule.apply(to: window.title) {
                    return name
                }
            }
        }

        // Priority 3: Window title as-is
        return window.title.isEmpty ? window.ownerName : window.title
    }

    /// Generate persistent key for a window
    func persistentKey(for window: WindowInfo) -> String {
        let bundleID = window.bundleID ?? window.ownerName
        let normalized = ruleName(for: window) ?? window.title
        return "\(bundleID):\(normalized)"
    }

    /// Get rule-based name if applicable
    private func ruleName(for window: WindowInfo) -> String? {
        guard let bundleID = window.bundleID else { return nil }
        for rule in rules {
            if rule.supportedBundleIDs.contains(bundleID),
               let name = rule.apply(to: window.title) {
                return name
            }
        }
        return nil
    }
}
