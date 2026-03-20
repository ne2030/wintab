# WinTab Known Issues & Solutions

## Issue Tracker

### CRASH-001: _postWindowNeedsUpdateConstraints (overlay dismiss)

**Status**: FIXED (v5)
**Severity**: Critical — app crash
**First seen**: 2026-03-09
**Crash files**: `WinTab-2026-03-09-150950.ips`, `WinTab-2026-03-10-004153.ips`, `WinTab-2026-03-10-203915.ips`, `WinTab-2026-03-10-211726.ips`, `WinTab-2026-03-10-212040.ips`

**Symptom**: App crashes when dismissing overlay (Option+` release or click). Sometimes immediate, sometimes after extended use (e.g., working in Zed then pressing hotkey).

**Root cause**: NSHostingView (SwiftUI) registers KVO observers on its parent NSWindow. When the window's state changes (orderOut, close, frame change, etc.), KVO fires `didChangeValue:forKey:` on the hosting view → `invalidateSafeAreaInsets` → `setNeedsUpdateConstraints` → `_postWindowNeedsUpdateConstraints`. If the window's display cycle is inactive (ordered out, suspended), this throws an NSException. Swift cannot catch NSExceptions.

**Crash stack** (identical across all crash reports):
```
NSHostingView.didChangeValue(forKey:)
→ invalidateSafeAreaInsets / invalidateSafeAreaCornerInsets
→ setNeedsUpdateConstraints
→ _informContainerThatSubviewsNeedUpdateConstraints
→ _postWindowNeedsUpdateConstraints  ← NSException thrown
→ [NSApplication _crashOnException:]  ← AppKit deliberately crashes
  (called from NSDisplayCycleFlush → CATransaction::flush_as_runloop_observer)
```

---

#### Attempt v1: `contentView = nil` → `orderOut`

**Code**:
```swift
panel?.contentView = nil   // detach NSHostingView
panel?.orderOut(nil)
isVisible = false
windows = []
```

**Result**: CRASH
**Why it failed**: Setting `contentView = nil` removes the hosting view from the view hierarchy, but NSHostingView's KVO observations on the window persist beyond removal. When `orderOut` changes window state, KVO fires on the now-detached hosting view → crash.
**Lesson**: Removing NSHostingView from a window does NOT immediately deregister its KVO observers.

---

#### Attempt v2: `contentView = nil` → `close()`

**Code**:
```swift
panel?.contentView = nil
panel?.close()  // instead of orderOut
```
Added `isReleasedWhenClosed = false` on OverlayWindow.

**Result**: CRASH
**Why it failed**: `close()` internally calls `orderOut` and other cleanup. Same KVO chain fires before the close completes. `close()` is not fundamentally different from `orderOut` for this bug.
**Lesson**: `close()` doesn't help — it triggers the same state changes that cause KVO.

---

#### Attempt v3: Replace contentView with inert `NSView()` → `orderOut` → deferred `close()`

**Code**:
```swift
panel?.contentView = NSView()  // replace hosting view with inert view
panel?.orderOut(nil)
isVisible = false
windows = []
DispatchQueue.main.async { panel?.close() }
```

**Result**: CRASH
**Why it failed**: Even though the hosting view is replaced, the `orderOut` happens in the same runloop. The display cycle observer (already scheduled in the current CATransaction) still fires and finds the window in an invalid state. The hosting view may still receive KVO notifications between `contentView = NSView()` and the actual KVO deregistration.
**Lesson**: `orderOut` invalidates the display cycle regardless of whether the hosting view is still attached. The problem is at the WINDOW level, not the view level.

---

#### Attempt v4: Reuse window + never orderOut (alpha=0 + offscreen)

**Code**:
```swift
// hideOverlay:
overlayPanel.alphaValue = 0
overlayPanel.setFrame(NSRect(x: -9999, y: -9999, width: 1, height: 1), display: false)
isVisible = false
windows = []

// showOverlay:
overlayPanel.alphaValue = 1
overlayPanel.setFrame(..., display: true)
overlayPanel.orderFrontRegardless()
```
Window is NEVER ordered out. Lazy-created once, reused forever.

**Result**: PARTIAL — passed 10 rapid toggles in automated test, but CRASHED after extended real usage (user worked in Zed for a while, then pressed hotkey).
**Why it failed**: Two problems discovered:
1. `setFrame()` itself triggers KVO → `didChangeValue:forKey:` → crash. Moving the window offscreen is a frame change.
2. macOS may suspend the display cycle for fully offscreen/occluded windows after some time. When @Published changes then trigger constraint updates, the display cycle is inactive → crash.
3. The **toast window** (separate from overlay) still used `orderOut` and was not fixed.
**Lesson**: ANY window state change (frame, order, visibility) can trigger KVO on the hosting view. Also: don't forget about OTHER windows using NSHostingView (toast).

**Also tried within v4**:
- Override `needsUpdateConstraints` property on `FirstMouseHostingView` with `alphaValue > 0` guard → **didn't intercept** because the crash comes from internal subviews of NSHostingView, not from FirstMouseHostingView itself.
- Override with `occlusionState.contains(.visible)` guard → **didn't work** because offscreen windows report as visible (nothing occluding them).
- `NSHostingController` instead of raw `NSHostingView` → **same crash** — NSHostingController wraps NSHostingView internally, same KVO problem.
- `SafeHostingView` with same guard for toast → **didn't help** — same reason as above.

**Key insight**: Swift property overrides on `needsUpdateConstraints` DO intercept ObjC calls to our subclass, BUT the crashing `setNeedsUpdateConstraints:` call may be on an internal subview INSIDE NSHostingView, not on our subclass directly. We cannot override methods on Apple's internal views.

---

#### Attempt v5 (CURRENT FIX): ObjC `SafePanel` — override `_postWindowNeedsUpdateConstraints` with `@try/@catch`

**Code**: `Sources/SafePanel/SafePanel.m`
```objc
@interface NSWindow (DisplayCyclePrivate)
- (void)_postWindowNeedsUpdateConstraints;
@end

@implementation SafePanel
- (void)_postWindowNeedsUpdateConstraints {
    @try {
        [super _postWindowNeedsUpdateConstraints];
    } @catch (NSException *exception) {
        // Silently catch display cycle constraint crash
    }
}
@end
```

`OverlayWindow` now inherits from `SafePanel` instead of `NSPanel`.

**Result**: **PASSED** — 30 ultra-rapid toggles at 0.1s interval, 0 crashes. Also passed extended real-world usage test.

**Why it works**: This is the ONLY approach that catches the exception at the exact throw site. The exception originates inside `-[NSWindow _postWindowNeedsUpdateConstraints]`, and ObjC `@try/@catch` is the only mechanism that can catch ObjC NSExceptions (Swift `do/catch` cannot).

**Why all Swift-only approaches fail**: The core problem is an NSException thrown by AppKit's ObjC code. Swift has no mechanism to catch NSExceptions. Every Swift-side attempt (removing views, changing frames, guarding properties, deferring to next runloop) failed because:
1. KVO fires asynchronously from display cycle observers
2. Internal NSHostingView subviews bypass our overrides
3. Any window state change can trigger the KVO chain
4. macOS can suspend display cycles for offscreen windows unpredictably

**Trade-offs**:
- Uses private API (`_postWindowNeedsUpdateConstraints`). Method has been stable since macOS 10.x.
- If Apple renames the method, the override silently stops (no interception, crash returns). Mitigated by crash reports — we'd detect the regression immediately.
- Silently swallowing the exception could theoretically leave constraints in a stale state, but in practice the constraint update simply retries on the next valid display cycle.

**Files**: `Sources/SafePanel/SafePanel.m`, `Sources/SafePanel/include/SafePanel.h`, `Package.swift`, `Sources/Views/OverlayWindow.swift`

---

### PERM-001: Screen Recording — WinTab not in system list

**Status**: Fixed
**Severity**: High — feature broken without permission

**Symptom**: User clicks "Open Settings" for Screen Recording. System Settings opens but WinTab is not in the app list.

**Root cause**: `CGRequestScreenCaptureAccess()` is what registers the app in macOS TCC Screen Recording list. It was being called inside the "Open Settings" button action simultaneously with `openScreenRecordingSettings()`, causing:
1. System alert popup AND system settings opening at the same time
2. Race condition where the app wasn't registered before settings opened

**Fix**:
- Call `CGRequestScreenCaptureAccess()` once in `PermissionGuideView.onAppear` → registers app + shows system alert
- "Open Settings" button only calls `openScreenRecordingSettings()` → no duplicate alert

**File**: `Sources/Views/PermissionGuideView.swift`

---

### PERM-002: Duplicate permission dialogs

**Status**: Fixed (same fix as PERM-001)
**Severity**: Medium — UX confusion

**Symptom**: Both system alert ("WinTab requires Screen Recording...") AND system settings panel appear simultaneously.

**Root cause**: `requestScreenRecording()` + `openScreenRecordingSettings()` called in same button action.

**Fix**: Separated into `onAppear` (request) and button (open settings only).

---

### PERF-001: Thumbnails re-captured every overlay open

**Status**: Fixed
**Severity**: Medium — slow overlay, flickering thumbnails

**Symptom**: Every time overlay opens, all thumbnails are freshly captured (visible loading/flicker).

**Root cause**: `NSCache` auto-evicts entries under memory pressure. Retina-resolution thumbnails (800x600 per window) are large, and macOS aggressively evicts them.

**Fix**:
1. Replaced `NSCache` with plain `Dictionary` — no auto-eviction
2. Reduced capture resolution from 2x (retina) to 1x — 75% memory reduction
3. Added `startMonitoring()` — pre-captures frontmost window on every app switch via `NSWorkspace.didActivateApplicationNotification`
4. Manual eviction at 30 entries (oldest-first)

**Files**: `Sources/Services/ThumbnailService.swift`, `Sources/ViewModels/OverlayViewModel.swift`, `Sources/App/AppDelegate.swift`

---

### BUILD-001: TCC permissions reset every rebuild

**Status**: Fixed
**Severity**: High — developer workflow blocker

**Symptom**: Every `swift build` + run requires re-granting Accessibility and Screen Recording permissions.

**Root cause**: Ad-hoc code signing (`codesign --sign -`) generates unique hash per binary. macOS TCC tracks permissions by signing identity → new build = new identity = lost permissions.

**Fix**:
1. Changed to stable `"SnapLens Dev"` certificate signing
2. Removed `tccutil reset Accessibility` call from build script
3. Added `--dev` flag for quick build+sign+launch cycle

**File**: `scripts/build-dmg.sh`

---

## Architecture Notes

### Overlay Window Lifecycle

```
showOverlay()
├── discoverWindows()
├── Apply cached thumbnails (instant display)
├── Create OverlayWindow + FirstMouseHostingView
├── orderFrontRegardless()
└── Task: capture fresh thumbnails (background)

hideOverlay()
├── overlayPanel.orderOut(nil)               ← safe: SafePanel catches exceptions
├── Clear @Published state
└── onOverlayDismissed()
NOTE: SafePanel (ObjC) overrides _postWindowNeedsUpdateConstraints
      with @try/@catch to prevent display cycle crash
```

### Thumbnail Lifecycle

```
App launch
└── startMonitoring() → observe didActivateApplicationNotification

User switches apps
└── preCaptureWindow(pid:) → capture frontmost window → cache

Option+` pressed (showOverlay)
├── cachedThumbnail(for:) → instant display from cache
└── captureThumbnails() → refresh only cache misses / stale (>5s)
```

---

### UI-001: 카드 하이라이트/썸네일 크기 불일치

**Status**: Open
**Severity**: Medium — visual quality
**Debug log**: `docs/debug-card-highlight.md`

**Symptom**: 파란 선택 테두리가 썸네일보다 크게 렌더링됨. 내부에 세 영역: 실제 창 + 회색 영역 + 빈 여백.

**Root cause**: ZStack에서 placeholder(`aspectRatio(16/10, .fit)`)와 thumbnail Image가 독립적으로 크기 결정. `.fit` 모드라 썸네일이 placeholder를 채우지 못하고, `.fill` + `.frame(maxWidth:∞)`는 ZStack 자체를 확장시킴.

**시도한 것**:
1. `.fit` → `.fill` 변경 + `.frame(maxWidth:∞, maxHeight:∞)` → ZStack이 placeholder보다 커짐 (실패)
2. `.fill` + `.frame()` 제거 → ZStack이 여전히 동일 크기 제안하므로 갭 유지 (부분 개선)
3. ZStack 대신 `.overlay` 사용 → `.fill`이 overlay bounds 내에서 완전히 채우지 못함 (부분 개선)
4. `.overlay` + `GeometryReader` + `.frame(width:height:)` → 미검증 (중단)

**핵심 교훈**: SwiftUI ZStack은 모든 children에게 같은 proposed size를 주고 결과는 가장 큰 child 기준. `.overlay`는 base view bounds에 제한. 하지만 `.fill`이 overlay 내에서도 완전히 채우지 못하는 경우가 있어 추가 조사 필요.

**다음 단계**: GeometryReader로 정확한 pixel 크기를 강제하는 접근 검증.

---

### UI-002: Glassmorphism 배경 불투명

**Status**: Open
**Severity**: Medium — visual quality
**ADR**: `profile/adr/ADR-010-overlay-background-rendering.md`

**Symptom**: 오버레이 배경이 불투명한 검은색. macOS Cmd+Tab 수준의 frosted glass 효과 필요.

**Root cause**: `NSVisualEffectView`의 material opacity는 시스템 제어. alphaValue를 SwiftUI NSViewRepresentable에서 설정하면 리셋됨. NSScreenSaverWindowLevel에서 `.behindWindow` blur가 제대로 동작하지 않을 수 있음.

**유망한 접근**: NSVisualEffectView를 수동 서브뷰(addSubview)로 넣어 SwiftUI 관리 밖에서 alphaValue 제어. 밝은 배경에서 blur+투명 부분 확인됨. 추가 검증 필요.

---

### Permission Check Flow

```
PermissionGuideView.onAppear
├── checkPermissions()
├── if !screenRecording → CGRequestScreenCaptureAccess() (register + alert)
└── startPollingIfNeeded() (every 3s)

"Open Settings" button
└── openScreenRecordingSettings() only (no duplicate alert)
```
