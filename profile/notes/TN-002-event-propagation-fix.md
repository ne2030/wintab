# TN-002: 키보드/마우스 이벤트 뒤 앱 전파 방지

- **Date**: 2026-03-15
- **Related**: ADR-002 (Amendment)

## 문제

오버레이가 보이는 동안 ESC, 방향키, 숫자키 등이 뒤 앱에 그대로 전달됨.
예: ESC로 오버레이를 닫으면 뒤 에디터에서도 ESC 동작(모달 닫기 등) 발생.

## 근본 원인

nonactivatingPanel은 앱을 activate하지 않으므로:
- 키 이벤트는 **active 앱**(뒤 앱)으로 라우팅됨
- `addGlobalMonitorForEvents`는 이벤트를 **관찰만** 하고 소비(consume) 불가
- `addLocalMonitorForEvents`는 앱이 active가 아니면 **아예 불리지 않음**

## 해결 (3중 방어)

### Layer 1: makeKeyAndOrderFront
```swift
// OverlayViewModel.swift — showOverlay()
overlayPanel.makeKeyAndOrderFront(nil)  // 패널을 key window로
overlayPanel.orderFrontRegardless()
```
패널이 key window가 되면 local monitor가 활성화된다.
nonactivatingPanel이므로 앱은 activate되지 않아 포커스 비탈취는 유지.

### Layer 2: Local monitor에서 이벤트 소비
```swift
// HotkeyService.swift
localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
    let handled = self?.handleKeyDown(event) ?? false
    return handled ? nil : event  // nil = 소비, event = 전달
}
```
`handleKeyDown`이 `Bool`을 반환하도록 변경. 처리한 이벤트는 `nil`을 반환해서 소비.

### Layer 3: SafePanel responder chain 소비
```objc
// SafePanel.m
- (void)keyDown:(NSEvent *)event {
    // super 미호출 → 이벤트 소비
}
- (void)cancelOperation:(id)sender {
    // 빈 오버라이드 → ESC의 AppKit 기본 동작 차단
}
```
Local monitor를 통과한 이벤트도 responder chain에서 최종 소비.

### 마우스 이벤트
```objc
// SafePanel.m
self.acceptsMouseMovedEvents = YES;

- (void)mouseMoved:(NSEvent *)event {
    [NSCursor.arrowCursor set];
    [super mouseMoved:event];  // SwiftUI hover 유지
}
```

## 이벤트 흐름 (수정 후)

```
키 입력 발생
  ↓
Global monitor: 관찰 (handleKeyDown 호출, 소비 불가)
  ↓
Local monitor: handleKeyDown → return true → return nil (소비!)
  ↓ (소비되었으므로 여기서 끝)
[SafePanel.keyDown: — local monitor를 통과한 경우에만 도달, 여기서도 소비]
  ↓
뒤 앱: 이벤트 도달하지 않음 ✓
```

## 변경 파일
- `Sources/SafePanel/SafePanel.m` — keyDown:, cancelOperation:, mouseMoved:, acceptsMouseMovedEvents
- `Sources/Services/HotkeyService.swift` — handleKeyDown → Bool, local monitor nil 반환
- `Sources/ViewModels/OverlayViewModel.swift` — makeKeyAndOrderFront 추가
