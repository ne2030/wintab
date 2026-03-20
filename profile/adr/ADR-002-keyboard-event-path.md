# ADR-002: 키보드 이벤트 경로 — Path A (Global Monitor Only, No makeKey)

- **Date**: 2026-03-07
- **Project**: WindowLens
- **Status**: accepted

## Context

WindowLens의 핵심 요구사항은 **overlay를 표시하면서 기존 앱의 포커스를 빼앗지 않는 것**이다. macOS에서 이를 구현하는 두 가지 경로가 있었다:

- **Path A**: NSPanel을 표시만 하고(`orderFrontRegardless`), `makeKey()` 호출을 하지 않음. 키보드 이벤트는 global monitor + local monitor로 수신.
- **Path B**: NSPanel에 `makeKey()`를 호출하여 키보드 이벤트를 직접 받음. 포커스가 패널로 이동하므로, 사용 후 원래 앱으로 복원 필요.

이것은 프로젝트 최대 리스크였다. modifier-held transient UI 패턴이 macOS에서 실현 가능한지 자체가 불확실했기 때문에, **Phase 0 spike(PoC)를 코드 한 줄 작성하기 전에 먼저 수행**했다.

## Decision

**Path A (Global Monitor Only)** 채택.

NSPanel 설정:
- `styleMask: [.nonactivatingPanel, .fullSizeContentView]`
- `canBecomeKey = true` (SwiftUI 렌더링에 필요)
- `hidesOnDeactivate = false` (다른 앱이 활성화되어도 패널 유지)
- `orderFrontRegardless()`로만 표시, `makeKey()` 절대 호출하지 않음

키보드 이벤트:
- `NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged)` → Option release 감지
- `NSEvent.addGlobalMonitorForEvents(matching: .keyDown)` → 백틱 반복, 방향키, 숫자키
- Local monitor도 동일하게 등록 (앱 자체가 활성화된 경우 대비)

## Alternatives Considered

| 대안 | 장점 | 탈락 이유 |
|------|------|-----------|
| Path B (`makeKey()` 사용) | 키보드 이벤트를 NSPanel이 직접 받아 코드가 단순함. TextField 등 입력 위젯 자연스럽게 동작 | 포커스가 패널로 이동하므로 원래 앱이 비활성화됨. 복원 로직이 필요하고, 복원 실패 시 UX 파괴적. "focus 비탈취"라는 핵심 요구사항 위반 |

## Consequences

### Positive
- **focus 비탈취 100% 보장**: spike에서 5개 테스트 시나리오 전부 통과 확인
- 원래 앱 복원 로직 불필요 → 코드 단순성
- Cmd+Tab과 동일한 "투명한" 인터랙션 패턴 달성

### Negative
- Global monitor는 Accessibility 권한 필수 (AXIsProcessTrusted)
- NSPanel 내부의 SwiftUI TextField(rename 기능)가 키보드 포커스를 직접 받지 못함 → HotkeyService에서 Cmd+R을 감지하고 ViewModel에서 상태 관리로 우회
- Global monitor는 이벤트를 "관찰"만 하고 소비(consume)할 수 없음 → 다른 앱이 같은 키 이벤트를 받을 수 있음

### Unknown
- 일부 앱(예: 게임, 전체화면 앱)에서 global monitor가 이벤트를 못 받을 수 있음

## Retrospective

Phase 0 spike를 먼저 돌린 것이 프로젝트에서 가장 중요한 결정이었다. 총 50줄 남짓의 코드로 Path A의 feasibility를 검증했고, 5개 시나리오(패널 표시, 순환, Option release, 포커스 유지, ESC 취소) 전부 통과를 확인한 후에야 본격 구현에 들어갔다. 만약 spike 없이 Path B로 시작했다면, 포커스 복원 버그로 상당한 시간을 낭비했을 것이다.

`hidesOnDeactivate = false` 설정을 빠트리면 패널이 다른 앱 전환 시 숨겨지는 버그가 발생한다는 것을 spike 과정에서 발견한 것도 큰 수확이었다.

---

## Amendment (2026-03-15): makeKeyAndOrderFront 추가

### 변경 사항
원래 결정: "`makeKey()` 절대 호출하지 않음" → **`makeKeyAndOrderFront` 호출 추가**

### 변경 이유
Global monitor의 치명적 한계 발견: **이벤트를 관찰만 하고 소비(consume)할 수 없다.**

결과: 오버레이가 보이는 동안 ESC, 방향키, 숫자키 등이 뒤 앱에 그대로 전달됨.
예) ESC로 오버레이를 닫으면 뒤 앱에서도 ESC 동작 발생.

### 해결 구조
```
makeKeyAndOrderFront → 패널이 key window
→ local monitor 활성화 (return nil로 이벤트 소비 가능)
→ SafePanel.keyDown: 오버라이드 (responder chain에서도 소비)
→ SafePanel.cancelOperation: 빈 오버라이드 (ESC 기본 동작 차단)
```

### 포커스 비탈취는 유지되는가?
**YES.** `makeKeyAndOrderFront`는 패널을 key window로 만들지만, `nonactivatingPanel` 스타일이므로 앱 자체를 activate하지 않는다. 뒤 앱은 여전히 active 상태를 유지한다. "포커스 비탈취"의 핵심은 앱 activation이지 key window가 아니다.

### 원래 ADR에서 잘못된 부분
"`makeKey()` 절대 호출하지 않음"은 너무 보수적이었다. spike에서 검증한 것은 "앱이 activate되지 않는 것"이었지, "key window가 되지 않는 것"이 아니었다. nonactivatingPanel + makeKey 조합은 안전하다.
