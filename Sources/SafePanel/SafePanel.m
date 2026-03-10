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

- (BOOL)canBecomeKeyWindow {
    return YES;
}

@end
