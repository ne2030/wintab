# ADR-009: 썸네일 캐시 전략 — 시간 기반 Invalidation + NSCache 자동 관리

- **Date**: 2026-03-08
- **Project**: WindowLens
- **Status**: accepted
- **Related**: [TN-001: 썸네일 flash 버그 수정](../notes/TN-001-thumbnail-flash-fix.md)

## Context

WindowLens는 overlay를 열 때마다 현재 앱의 window 썸네일을 캡처한다. 기존 구현에서는 overlay를 닫을 때 `NSCache`를 전부 삭제(`clearCache()`)했다. 이로 인해:

1. 매번 SCScreenshotManager / CGWindowListCreateImage를 호출해야 함
2. 캡처에 수백ms가 소요되어 overlay가 썸네일 없이 먼저 표시되는 UX 버그 발생
3. 빠르게 반복 활성화할 때 불필요한 시스템 리소스 소비

캐시를 유지하면서도 window 내용 변경을 반영하는 전략이 필요했다.

## Decision

**시간 기반 캐시 invalidation (TTL 5초) + NSCache 자동 메모리 관리** 채택.

```swift
private class CachedThumbnail: NSObject {
    let image: NSImage
    let capturedAt: Date
    init(image: NSImage) {
        self.image = image
        self.capturedAt = Date()
    }
}

// 캐시 조회 시 TTL 체크
if let cached = cache.object(forKey: key),
   now.timeIntervalSince(cached.capturedAt) < cacheMaxAge {
    results[window.id] = cached.image  // 신선한 캐시 → 재사용
} else {
    uncached.append(window)  // 만료됨 → 재캡처
}
```

- `hideOverlay()`에서 `clearCache()` 제거
- NSCache의 `countLimit = 20` 유지 (메모리 압박 시 OS가 자동 eviction)
- TTL 5초: overlay를 닫았다가 5초 안에 다시 열면 캐시 히트, 그 이후는 재캡처

## Alternatives Considered

| 대안 | 장점 | 탈락 이유 |
|------|------|-----------|
| 매번 캐시 삭제 (기존 방식) | 항상 최신 썸네일 보장 | 매번 캡처 → 수백ms 지연 → 썸네일 없이 패널이 먼저 표시되는 UX 버그. Option+`를 빠르게 반복하면 체감 성능 저하 심각 |
| 캐시 영구 유지 (TTL 없음) | 가장 빠른 응답. 캡처 비용 0 | window 내용이 바뀌어도 옛 썸네일이 표시됨. 사용자가 파일을 편집해도 이전 화면이 보임 → 혼란 |
| 이벤트 기반 invalidation (window 변경 감지) | 필요할 때만 정확히 재캡처 | macOS에서 window 콘텐츠 변경 이벤트를 신뢰할 수 있게 받을 방법이 없음. AX notification은 타이틀 변경만 감지, 화면 내용 변경은 감지 불가 |

## Consequences

### Positive
- **5초 내 재활성화**: 캐시 히트 → 즉시 표시 (캡처 대기 없음)
- **UX 버그 해결**: 썸네일이 준비된 후 패널 표시
- **시스템 리소스 절약**: 반복 활성화 시 SCScreenshotManager 호출 횟수 감소
- **메모리 안전**: NSCache가 메모리 압박 시 자동으로 항목 삭제 → OOM 위험 없음

### Negative
- 5초 이내에 window 내용이 바뀌면 옛 썸네일이 표시될 수 있음 (실제로는 거의 문제 없음 — overlay를 열고 닫는 사이에 window 내용이 바뀔 일이 드묾)
- `CachedThumbnail` 래퍼 클래스 추가 (NSCache가 NSObject 서브클래스를 요구하므로)

### Unknown
- 최적의 TTL 값 (5초가 적절한지 실사용 피드백 필요)
- 매우 많은 window(10개+)에서 초기 캡처 시간이 여전히 길 수 있음 (병렬 캡처로 완화하고 있지만)

## Retrospective

기존의 "매번 삭제" 전략은 "항상 최신"이라는 장점이 있었지만, 실제로 사용자에게는 "느린 것"과 "약간 옛날 것"중에 "약간 옛날 것"이 훨씬 나은 경험이다. 특히 window 전환 도구는 속도가 핵심 가치이므로, 캡처 대기로 인한 지연은 치명적이었다.

TTL 5초는 "Option+`를 닫았다 다시 여는 일반적 시간"과 "window 내용이 유의미하게 바뀌는 시간" 사이의 균형점이다. 실사용 후 조정 가능.
