# ADR-003: 글로벌 핫키 API — Carbon RegisterEventHotKey

- **Date**: 2026-03-07
- **Project**: WindowLens
- **Status**: accepted

## Context

macOS에서 시스템 전역 핫키(Option+`)를 등록해야 한다. 어떤 앱이 활성화되어 있든 핫키를 눌렀을 때 WindowLens가 반응해야 하므로, 앱 레벨이 아닌 OS 레벨 핫키 등록이 필요하다.

## Decision

**Carbon `RegisterEventHotKey` API**를 사용한다.

```swift
var hotkeyID = EventHotKeyID()
hotkeyID.signature = OSType(0x574C_4E53) // "WLNS"
hotkeyID.id = 1

RegisterEventHotKey(
    50,                     // keycode for `
    UInt32(optionKey),      // Option modifier
    hotkeyID,
    GetApplicationEventTarget(),
    0,
    &hotKeyRef
)
```

Carbon callback은 C function pointer를 요구하므로, Swift에서는 `static var shared` 패턴으로 인스턴스에 접근한다.

## Alternatives Considered

| 대안 | 장점 | 탈락 이유 |
|------|------|-----------|
| MASShortcut (오픈소스 라이브러리) | API가 Swift-friendly. UI 바인딩 지원 | 외부 의존성 추가. 내부적으로 Carbon API를 래핑한 것이므로 직접 사용하는 것과 큰 차이 없음. MVP에 불필요한 추상화 |
| `NSEvent.addGlobalMonitorForEvents(.keyDown)` | 순수 Cocoa API | 핫키 "등록"이 아니라 모든 keyDown을 관찰하는 것. 다른 앱의 키 입력도 전부 수신하므로 비효율적이고, 특정 조합만 시스템에 예약할 수 없음 |
| CGEvent tap | 더 저수준 제어 가능 | 과도한 복잡도. 핫키 하나 등록하는 데 overkill |

## Consequences

### Positive
- OS 레벨에서 핫키가 예약됨 → 다른 앱에 이벤트가 전달되지 않음 (충돌 방지)
- 매우 안정적이고 검증된 API (macOS 핫키 앱들의 사실상 표준)
- 외부 의존성 없음

### Negative
- Carbon API는 "deprecated" 표시이지만, Apple이 대체 API를 제공하지 않아 실질적으로 유일한 선택지
- C function pointer 콜백 패턴이 Swift에서 자연스럽지 않음 → `static var shared` 싱글톤 우회 필요
- `EventHotKeyID.signature`에 4-byte OSType을 수동 지정해야 함

### Unknown
- Apple이 향후 macOS에서 Carbon hotkey API를 실제로 제거할 가능성 (현재까지 10년 이상 deprecated 상태이지만 동작)
- Swift 6 strict concurrency에서 `static var shared` 패턴의 Sendable 준수 문제

## Retrospective

Carbon API가 "deprecated"라는 표시 때문에 처음에는 MASShortcut을 고려했지만, MASShortcut 자체가 내부적으로 Carbon을 쓰고 있어 추상화 이점이 없었다. macOS에서 글로벌 핫키 등록의 현실은 "Carbon이 유일한 방법"이다. Apple이 대체 API를 내놓을 때까지 이 상태가 계속될 것이다. Spike에서 직접 동작을 확인했으므로 확신을 갖고 채택했다.
