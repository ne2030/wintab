import Foundation

struct ObsidianNamingRule: NamingRule {
    let supportedBundleIDs = ["md.obsidian"]

    func apply(to title: String) -> String? {
        // Format: "noteName - vaultName - Obsidian vX.X.X"
        let parts = title.components(separatedBy: " - ")
        guard parts.count >= 3 else { return nil }

        let note = parts[0].trimmingCharacters(in: .whitespaces)
        let vault = parts[1].trimmingCharacters(in: .whitespaces)
        return "\(vault) · \(note)"
    }
}
