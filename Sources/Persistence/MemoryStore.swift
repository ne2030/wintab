import Foundation

final class MemoryStore {
    static let shared = MemoryStore()

    private var store: WindowMemoryStore
    private var sessionMap: [UInt32: String] = [:]  // CGWindowID -> persistentKey
    private let fileURL: URL
    private let cleanupThreshold: TimeInterval = 30 * 24 * 60 * 60  // 30 days

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("WinTab")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("memory.json")

        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode(WindowMemoryStore.self, from: data) {
            store = decoded
        } else {
            store = WindowMemoryStore()
        }

        cleanupOldEntries()
    }

    // MARK: - Session Map

    func registerSession(windowID: UInt32, persistentKey: String) {
        sessionMap[windowID] = persistentKey
    }

    func persistentKey(forWindowID windowID: UInt32) -> String? {
        sessionMap[windowID]
    }

    // MARK: - Alias

    func alias(forKey key: String) -> String? {
        store.entries[key]?.alias
    }

    func setAlias(_ alias: String?, forKey key: String) {
        if store.entries[key] != nil {
            store.entries[key]?.alias = alias
        }
        save()
    }

    /// Migrate alias when title changes (window still identified by CGWindowID)
    func migrateAlias(windowID: UInt32, newPersistentKey: String) {
        guard let oldKey = sessionMap[windowID],
              oldKey != newPersistentKey,
              let oldEntry = store.entries[oldKey] else { return }

        // Move alias to new key
        var newEntry = store.entries[newPersistentKey] ?? WindowMemoryEntry(
            bundleID: oldEntry.bundleID,
            normalizedTitle: String(newPersistentKey.split(separator: ":", maxSplits: 1).last ?? ""),
            lastUsed: Date(),
            useCount: 0
        )
        newEntry.alias = oldEntry.alias
        store.entries[newPersistentKey] = newEntry

        // Remove old alias
        store.entries[oldKey]?.alias = nil

        // Update session map
        sessionMap[windowID] = newPersistentKey
        save()
    }

    // MARK: - Usage Tracking

    func recordUsage(forKey key: String, bundleID: String, normalizedTitle: String) {
        if var entry = store.entries[key] {
            entry.lastUsed = Date()
            entry.useCount += 1
            store.entries[key] = entry
        } else {
            store.entries[key] = WindowMemoryEntry(
                bundleID: bundleID,
                normalizedTitle: normalizedTitle,
                lastUsed: Date(),
                useCount: 0
            )
        }
        save()
    }

    func lastUsed(forKey key: String) -> Date? {
        store.entries[key]?.lastUsed
    }

    // MARK: - Persistence

    private func save() {
        guard let data = try? JSONEncoder().encode(store) else { return }
        try? data.write(to: fileURL)
    }

    private func cleanupOldEntries() {
        let cutoff = Date().addingTimeInterval(-cleanupThreshold)
        store.entries = store.entries.filter { $0.value.lastUsed > cutoff }
        save()
    }
}
