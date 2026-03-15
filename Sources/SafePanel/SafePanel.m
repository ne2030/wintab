#import "SafePanel.h"

@interface NSWindow (DisplayCyclePrivate)
- (void)_postWindowNeedsUpdateConstraints;
@end

@implementation SafePanel

- (instancetype)initSafeWithContentRect:(NSRect)contentRect {
    self = [super initWithContentRect:contentRect
                            styleMask:NSWindowStyleMaskNonactivatingPanel | NSWindowStyleMaskFullSizeContentView
                              backing:NSBackingStoreBuffered
                                defer:NO];
    if (self) {
        self.level = NSScreenSaverWindowLevel;
        self.opaque = NO;
        self.backgroundColor = NSColor.clearColor;
        self.titlebarAppearsTransparent = YES;
        self.titleVisibility = NSWindowTitleHidden;
        self.movableByWindowBackground = NO;
        self.hidesOnDeactivate = NO;
        self.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;
        self.animationBehavior = NSWindowAnimationBehaviorUtilityWindow;
        self.releasedWhenClosed = NO;
        self.acceptsMouseMovedEvents = YES;
    }
    return self;
}

/// Catch the NSException that AppKit throws when SwiftUI's NSHostingView
/// triggers constraint updates on a window whose display cycle is inactive.
- (void)_postWindowNeedsUpdateConstraints {
    @try {
        [super _postWindowNeedsUpdateConstraints];
    } @catch (NSException *exception) {
        // Silently swallow — this is a known macOS display cycle bug
        // when using NSHostingView in panels that are hidden/offscreen.
    }
}

- (void)mouseMoved:(NSEvent *)event {
    [NSCursor.arrowCursor set];
    [super mouseMoved:event];
}

/// Consume all key events so they don't propagate to apps behind the overlay.
/// HotkeyService's event monitors still process them before they reach here.
- (void)keyDown:(NSEvent *)event {
    // Intentionally not calling super — consumes the event.
}

/// Prevent AppKit from treating ESC as cancelOperation.
- (void)cancelOperation:(id)sender {
}

- (BOOL)canBecomeKeyWindow {
    return YES;
}

@end
