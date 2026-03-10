import Foundation

struct WindowMemoryEntry: Codable {
    let bundleID: String
    var normalizedTitle: String
    var alias: String?
    var lastUsed: Date
    var useCount: Int

    var persistentKey: String {
        "\(bundleID):\(normalizedTitle)"
    }
}

struct WindowMemoryStore: Codable {
    var entries: [String: WindowMemoryEntry]  // keyed by persistentKey

    init() {
        entries = [:]
    }
}
