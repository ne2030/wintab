# ADR-006: 메모리 키 전략 — Dual Key (CGWindowID + bundleID:normalizedTitle)

- **Date**: 2026-03-07
- **Project**: WindowLens
- **Status**: accepted

## Context

WindowLens는 각 window에 대해 alias, lastUsed, useCount 등의 메타데이터를 저장한다. 이 데이터를 window와 연결하는 "키"를 어떻게 설계할지가 문제였다.

핵심 도전:
- **CGWindowID**는 앱 실행 중에는 유일하고 안정적이지만, 앱을 재시작하면 변한다 (session-bound).
- **Window title**은 파일을 저장하거나 탭을 전환하면 실시간으로 변한다.
- 사용자가 지정한 alias는 앱 재시작 후에도, 타이틀이 변해도 유지되어야 한다.

## Decision

**Dual key 전략** 채택:

1. **Session key**: `CGWindowID` (UInt32)
   - 런타임 중 빠른 조회용
   - `sessionMap: [UInt32: String]` — CGWindowID → persistentKey 매핑
   - 앱 재시작 시 리셋

2. **Persistent key**: `bundleID:normalizedTitle` (String)
   - 디스크 저장용 (`memory.json`)
   - 형식: `"com.microsoft.VSCode:backend-api · routes.ts"`
   - 앱 재시작 후에도 동일 window 인식 가능

3. **Alias 마이그레이션**: window title이 변하면 session key(CGWindowID)를 통해 old persistent key를 추적하고, alias를 new persistent key로 이동.

```swift
func migrateAlias(windowID: UInt32, newPersistentKey: String) {
    guard let oldKey = sessionMap[windowID],
          oldKey != newPersistentKey,
          let oldEntry = store.entries[oldKey] else { return }
    // alias를 새 키로 이동
    var newEntry = store.entries[newPersistentKey] ?? ...
    newEntry.alias = oldEntry.alias
    store.entries[newPersistentKey] = newEntry
    store.entries[oldKey]?.alias = nil
    sessionMap[windowID] = newPersistentKey
}
```

## Alternatives Considered

| 대안 | 장점 | 탈락 이유 |
|------|------|-----------|
| CGWindowID만 사용 | 런타임에서 유일하고 빠름 | 앱 재시작하면 ID가 변함. alias, 사용 기록 등 persistent 데이터를 세션 간 유지할 수 없음 |
| Window title만 사용 | 구현 단순 | 파일 저장, 탭 전환으로 title이 변하면 alias가 유실됨. VSCode에서 파일 하나 열면 alias 날아감 |
| UUID 자체 생성 + AX attribute로 window 매칭 | 완전히 안정적인 키 | AXUIElement에서 고유 식별자를 신뢰할 수 있는 방법이 없음. window를 닫았다 다시 열면 매칭 불가 |

## Consequences

### Positive
- 런타임 성능: CGWindowID로 O(1) 조회
- 세션 간 연속성: bundleID:normalizedTitle로 "같은 프로젝트를 다시 열면" alias가 복원됨
- Title 변경에 대한 resilience: session 중에는 CGWindowID가 anchor 역할을 해서 alias 마이그레이션 가능

### Negative
- 두 계층의 키 관리로 코드 복잡도 증가
- Title normalization 로직이 naming engine과 결합됨
- 앱 재시작 + title 변경이 동시에 발생하면 매칭 실패 가능 (edge case)

### Unknown
- persistent key의 충돌 가능성 (같은 앱에서 동일한 normalized title을 가진 두 window)
- 대량의 window 기록이 쌓였을 때 memory.json 파일 크기 이슈 (현재 30일 cleanup으로 완화)

## Retrospective

window 식별은 예상보다 까다로운 문제였다. macOS가 window에 대해 stable한 persistent ID를 제공하지 않기 때문에, 어떤 단일 키도 완벽하지 않다. Dual key는 "런타임 안정성(CGWindowID) + 세션 간 연속성(persistent key)"을 각각의 장점을 조합한 실용적 해결책이다. 완벽하지는 않지만, 실제 사용 패턴(같은 프로젝트를 반복적으로 여는 개발자)에는 충분히 잘 작동한다.
