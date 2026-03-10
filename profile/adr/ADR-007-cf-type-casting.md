# ADR-007: CoreFoundation 타입 캐스팅 — CFGetTypeID + unsafeBitCast

- **Date**: 2026-03-07
- **Project**: WindowLens
- **Status**: accepted

## Context

WindowLens는 AXUIElement API를 통해 window 정보를 조회한다. AXUIElementCopyAttributeValue는 `CFTypeRef?`를 반환하고, 이를 `AXUIElement`, `AXValue` 등 구체 타입으로 캐스팅해야 한다.

## Decision

**`CFGetTypeID()` 검증 + `unsafeBitCast()`** 패턴으로 안전한 타입 캐스팅을 수행한다.

```swift
// CFTypeRef → AXUIElement
guard CFGetTypeID(focusedWindowRef!) == AXUIElementGetTypeID() else { return nil }
let focusedWindow = unsafeBitCast(focusedWindowRef, to: AXUIElement.self)

// CFTypeRef → AXValue
guard CFGetTypeID(posRef) == AXValueGetTypeID() else { return nil }
AXValueGetValue(unsafeBitCast(posRef, to: AXValue.self), .cgPoint, &position)
```

## Alternatives Considered

| 대안 | 장점 | 탈락 이유 |
|------|------|-----------|
| `as?` conditional downcast | Swift 표준 패턴. 코드 직관적 | **컴파일 에러 발생**. CoreFoundation toll-free bridged 타입은 `as?`가 항상 성공하므로 Swift 컴파일러가 "conditional cast always succeeds" 에러를 발생시킴. `as?`는 실제로 타입 검증을 하지 않아 잘못된 타입을 캐스팅해도 crash 가능 |
| `as!` force downcast | 코드 한 줄로 간결 | 잘못된 타입이 들어오면 즉시 crash. AX API는 예상과 다른 타입을 반환할 수 있으므로 위험 |

## Consequences

### Positive
- 런타임 타입 안전성 보장: CFGetTypeID로 실제 타입을 먼저 확인
- crash 방지: 잘못된 타입이 들어오면 nil 반환으로 graceful handling
- 컴파일 에러 없음

### Negative
- `unsafeBitCast`라는 이름이 "unsafe"를 포함해 위험해 보이지만, CFGetTypeID로 사전 검증하므로 실제로는 안전
- CoreFoundation 타입 시스템에 대한 깊은 이해가 필요 (코드 유지보수자에게 진입장벽)

### Unknown
- Swift의 향후 버전에서 CF 타입 브릿징이 개선될 가능성

## Retrospective

**이것은 처음에 실패한 접근에서 배운 케이스다.**

최초 구현에서 `as?` conditional downcast를 사용했더니 Swift 컴파일러가 에러를 냈다:
```
Conditional downcast from 'CFTypeRef' (aka 'AnyObject') to 'AXUIElement' always succeeds
```

CoreFoundation 타입은 Swift에서 toll-free bridging 되어 `as?`가 항상 성공한다. 즉 `as?`는 실제로 타입 검증을 하지 않는다. AXUIElement를 기대하는데 AXValue가 들어와도 `as?`가 통과하고, 이후 사용 시 crash가 발생한다.

해결: `CFGetTypeID()`로 CoreFoundation 레벨에서 실제 타입 ID를 비교한 후, `unsafeBitCast`로 캐스팅. 이렇게 하면 타입 안전성을 Swift 컴파일러 대신 직접 보장하게 된다.

**교훈**: Swift의 타입 시스템이 CoreFoundation과 만나는 지점에서는 Swift의 일반적인 패턴(as?, as!)이 기대대로 동작하지 않는다. CF 타입 작업 시 항상 CFGetTypeID 패턴을 써야 한다.
