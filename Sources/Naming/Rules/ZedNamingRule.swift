import Foundation

struct ZedNamingRule: NamingRule {
    let supportedBundleIDs = ["dev.zed.Zed", "dev.zed.Zed-Preview"]

    func apply(to title: String) -> String? {
        // Format: "path/to/project - Zed"
        let parts = title.components(separatedBy: " — ")  // Zed uses em dash
        let path: String
        if parts.count >= 2 {
            path = parts[0].trimmingCharacters(in: .whitespaces)
        } else {
            // Try regular dash
            let dashParts = title.components(separatedBy: " - ")
            guard dashParts.count >= 2 else { return nil }
            path = dashParts[0].trimmingCharacters(in: .whitespaces)
        }

        // Get last path component
        let lastComponent = (path as NSString).lastPathComponent
        return lastComponent.isEmpty ? nil : lastComponent
    }
}
