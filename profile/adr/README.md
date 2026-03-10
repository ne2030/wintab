# WindowLens MVP — Architecture Decision Records

WindowLens 개발 과정에서 내린 주요 기술 결정을 기록한 문서 모음.

각 ADR은 "뭘 했는가"가 아니라 **"왜 그렇게 했는가"**, 그리고 **"처음 시도에서 실패한 것은 무엇이고 어떻게 해결했는가"**를 기록한다.

---

## 목차

| # | 결정 | 핵심 요약 | 실패 경험 |
|---|------|-----------|-----------|
| [001](ADR-001-hotkey-selection.md) | 핫키 선택 | Option+` 채택. Cmd+'(두 손 필요), Cmd+`(기존 기능 덮어쓰기) 탈락 | — |
| [002](ADR-002-keyboard-event-path.md) | 키보드 이벤트 경로 | Path A (global monitor, no makeKey) 채택. Phase 0 spike로 검증 | — |
| [003](ADR-003-hotkey-api-carbon.md) | 글로벌 핫키 API | Carbon RegisterEventHotKey. deprecated이지만 유일한 선택지 | — |
| [004](ADR-004-ui-framework-swiftui-nspanel.md) | UI 프레임워크 | SwiftUI(콘텐츠) + NSPanel(컨테이너) 하이브리드 | — |
| [005](ADR-005-thumbnail-capture-strategy.md) | 썸네일 캡처 | SCScreenshotManager(14.4+) + CGWindowList(14.0~) 이중 구조 | — |
| [006](ADR-006-memory-key-strategy.md) | 메모리 키 전략 | Dual key: CGWindowID(세션) + bundleID:title(영구) | — |
| [007](ADR-007-cf-type-casting.md) | CF 타입 캐스팅 | CFGetTypeID + unsafeBitCast | `as?` 컴파일 에러 |
| [008](ADR-008-async-bridging-continuation.md) | 비동기 브릿징 | withCheckedContinuation | DispatchSemaphore deadlock |
| [009](ADR-009-thumbnail-cache-strategy.md) | 썸네일 캐시 전략 | TTL 5초 + NSCache 자동 관리. 매번 clearCache() 제거 | 매번 삭제 → 매번 재캡처 → flash 버그 |

## Engineering Notes

버그 수정, 성능 개선 등 ADR보다 가벼운 기술 기록. → [`profile/notes/`](../notes/)

| # | 제목 | 관련 ADR |
|---|------|----------|
| [TN-001](../notes/TN-001-thumbnail-flash-fix.md) | 썸네일 없는 overlay flash 버그 수정 | ADR-009 |

---

## 핵심 교훈 요약

### 검증 먼저, 코드는 나중에
- **ADR-002**: modifier-held transient UI라는 프로젝트 최대 리스크를 Phase 0 spike(50줄 PoC)로 먼저 검증. 본격 구현 18개 파일 작성 전에 feasibility 확인.

### Swift + CoreFoundation 경계의 함정
- **ADR-007**: Swift의 `as?`가 CF 타입에서는 타입 검증을 하지 않음. `CFGetTypeID()` 패턴 필수.
- **ADR-008**: Swift Concurrency의 cooperative thread pool에서 `DispatchSemaphore.wait()`는 deadlock. `withCheckedContinuation` 사용 필수.

### macOS API 현실
- **ADR-003**: 글로벌 핫키 등록은 10년 넘게 deprecated된 Carbon API가 유일한 방법.
- **ADR-005**: 최신 API(SCScreenshotManager)는 OS 버전 제한이 있으므로 fallback 전략 필수.

### 사용자 중심 결정
- **ADR-001**: 핫키는 기술적 편의가 아니라 ergonomics(한 손 조작, 마우스 병행)로 결정.
- **ADR-002**: focus 비탈취는 UX 핵심 요구사항이므로, 코드 단순성보다 우선.

### 체감 성능이 정확성보다 중요할 때
- **ADR-009**: "항상 최신 썸네일"보다 "즉시 표시"가 window 전환 도구에서는 더 중요. TTL 캐시로 균형.
