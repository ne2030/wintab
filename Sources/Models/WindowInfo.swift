import AppKit

struct WindowInfo: Identifiable, Equatable {
    let id: CGWindowID
    let ownerName: String
    let ownerPID: pid_t
    let bundleID: String?
    let title: String
    let bounds: CGRect
    let isMinimized: Bool
    let isOnScreen: Bool
    var thumbnail: NSImage?
    var contextName: String?

    var displayName: String {
        contextName ?? (title.isEmpty ? ownerName : title)
    }

    static func == (lhs: WindowInfo, rhs: WindowInfo) -> Bool {
        lhs.id == rhs.id
    }
}
