#import <AppKit/AppKit.h>

/// NSPanel subclass that catches _postWindowNeedsUpdateConstraints
/// NSException thrown during the display cycle when SwiftUI's
/// NSHostingView triggers constraint updates on a hidden window.
@interface SafePanel : NSPanel

- (instancetype)initSafeWithContentRect:(NSRect)contentRect;

@end
