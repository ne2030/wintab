import Foundation

struct VSCodeNamingRule: NamingRule {
    let supportedBundleIDs = ["com.microsoft.VSCode", "com.microsoft.VSCodeInsiders"]

    func apply(to title: String) -> String? {
        // Format: "filename - projectName - Visual Studio Code"
        // or: "filename - projectName - Visual Studio Code - Insiders"
        let parts = title.components(separatedBy: " - ")
        guard parts.count >= 3 else { return nil }

        let filename = parts[0].trimmingCharacters(in: .whitespaces)
        let project = parts[1].trimmingCharacters(in: .whitespaces)
        return "\(project) · \(filename)"
    }
}
