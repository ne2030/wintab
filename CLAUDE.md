# WinTab (WindowLens) — AI Agent Instructions

## Before code changes — ADR lookup (read only what's relevant)

ADRs는 `profile/adr/`에 있다. 전부 읽지 말고, 변경 영역에 해당하는 것만 읽는다:

| 변경 영역 | 읽을 문서 |
|-----------|----------|
| NSPanel, 윈도우 레벨, 포커스 | ADR-002, ADR-004 |
| 키보드/마우스 이벤트 처리 | ADR-002, TN-002 |
| 오버레이 배경, blur, 투명도 | ADR-010 |
| 핫키 등록/변경 | ADR-003 |
| 썸네일 캡처/캐시 | ADR-005, ADR-009, TN-001 |
| 창 이름/메모리 | ADR-006 |
| 과거 버그 확인 | docs/ISSUES.md (해당 섹션만) |

**변경이 ADR과 충돌하면** → ADR을 먼저 업데이트하고 코드를 변경한다.

## Architecture Overview

```
┌─ AppDelegate ─────────────────────────────────────────┐
│  owns HotkeyService (Carbon hotkey + event monitors)  │
│  owns OverlayViewModel (@Published → SwiftUI)         │
└───────────────────────────────────────────────────────┘
         │                           │
         ▼                           ▼
┌─ HotkeyService ──────┐   ┌─ OverlayViewModel ────────┐
│ Carbon RegisterHotKey │   │ WindowDiscoveryService    │
│ Global event monitors │   │ ThumbnailService          │
│ Local event monitors  │   │ WindowNamingEngine        │
│ State: idle/active    │   │ OverlayWindow (SafePanel) │
└───────────────────────┘   └───────────────────────────┘
                                      │
                                      ▼
                            ┌─ SafePanel (ObjC) ────────┐
                            │ NSPanel subclass           │
                            │ nonactivatingPanel         │
                            │ canBecomeKey = YES         │
                            │ _postWindowNeedsUpdateCon… │
                            │ keyDown:/cancelOperation:  │
                            └───────────────────────────┘
                                      │
                                      ▼
                            ┌─ SwiftUI Layer ───────────┐
                            │ OverlayView (ZStack)      │
                            │ VisualEffectBackground    │
                            │ WindowCardView (grid)     │
                            └───────────────────────────┘
```

## Key Event Flow

```
User presses key while overlay is visible:

1. Carbon hotkey handler (trigger key only, first press)
2. Global NSEvent monitor (.keyDown) — observes but CANNOT consume
3. Local NSEvent monitor (.keyDown) — CAN consume (return nil)
4. NSPanel responder chain: keyDown: → cancelOperation: (ESC)

Panel must be key window (makeKeyAndOrderFront) for local monitor to fire.
See ADR-002 (updated), TN-002.
```

## macOS Platform Constraints (learned the hard way)

### NSVisualEffectView
- Material opacity is SYSTEM-CONTROLLED — cannot be adjusted via alphaValue
- SwiftUI's NSViewRepresentable may reset NSView properties in update cycles
- At NSScreenSaverWindowLevel, .behindWindow blur may not composite lower windows
- Workaround: use NSVisualEffectView as manual subview of container NSView, set alphaValue on subview (SwiftUI can't reset it)
- See ADR-010

### NSPanel (nonactivatingPanel)
- App does NOT become active → key events go to the active app behind
- Global monitors observe but cannot consume events
- Local monitors only fire when panel is key window
- makeKeyAndOrderFront is needed for local monitor to work (ADR-002 updated)
- keyDown: override on panel consumes events that pass through monitors
- See TN-002

### SwiftUI Layout in ZStack
- ZStack proposes SAME size to ALL children — size = largest child
- .overlay constrains child to base view's exact bounds
- Image with .fill + .frame(maxWidth: .infinity) EXPANDS ZStack beyond placeholder
- Use .overlay (not ZStack) when child must be constrained to base view size

## Remaining Issues

- [ ] Card highlight/thumbnail size mismatch — see docs/debug-card-highlight.md
- [ ] Glassmorphism transparent blur background — see ADR-010
