import AppKit
import SwiftUI
import SafePanel

/// Thin wrapper around SafePanel (ObjC) which catches the
/// _postWindowNeedsUpdateConstraints NSException that SwiftUI's
/// NSHostingView triggers during the display cycle.
class OverlayWindow: SafePanel {
    convenience init(contentRect: NSRect) {
        self.init(safeWithContentRect: contentRect)
    }
}

/// NSHostingView subclass that accepts the first mouse click immediately,
/// so users don't need to click twice on the non-activating panel.
class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
