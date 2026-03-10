# ADR-005: 썸네일 캡처 전략 — ScreenCaptureKit + CGWindowList 이중 구조

- **Date**: 2026-03-07
- **Project**: WindowLens
- **Status**: accepted

## Context

각 window의 thumbnail preview를 캡처해야 한다. macOS에서 window 캡처에 사용할 수 있는 API가 두 가지 있다:

1. **ScreenCaptureKit** (`SCScreenshotManager`): macOS 14.4+에서 사용 가능. 비동기, 고해상도, Apple 권장.
2. **CGWindowListCreateImage**: macOS 10.5+부터 존재. 동기 API, 안정적이지만 레거시.

문제: WindowLens의 deployment target은 **macOS 14.0**이지만, SCScreenshotManager는 **macOS 14.4**부터 사용 가능. 0.4 버전의 갭이 존재한다.

## Decision

**`#available(macOS 14.4, *)` 분기**로 이중 구조 채택.

```swift
private func captureWindow(_ window: WindowInfo) async -> NSImage? {
    if #available(macOS 14.4, *) {
        return await captureWithScreenCaptureKit(window)
    } else {
        return await captureWithCGWindowList(window)
    }
}
```

- macOS 14.4+: `SCScreenshotManager.captureImage()` 사용. 실패 시 CGWindowList로 fallback.
- macOS 14.0~14.3: `CGWindowListCreateImage()` 직접 사용.
- 모든 캡처는 `TaskGroup`으로 병렬 수행. NSCache(countLimit 20)로 캐싱.

## Alternatives Considered

| 대안 | 장점 | 탈락 이유 |
|------|------|-----------|
| CGWindowListCreateImage만 사용 | 코드 단순. 모든 macOS 14.x에서 동작 | Apple이 deprecated 방향으로 가고 있음. ScreenCaptureKit이 더 나은 품질과 성능 제공 |
| SCScreenshotManager만 사용 (target을 14.4로 올림) | 코드 단순. 최신 API만 사용 | macOS 14.0~14.3 사용자를 배제하게 됨. 불필요한 시장 축소 |
| SCStream (실시간 스트리밍) | 실시간 preview 가능 | 단일 스냅샷에 오버킬. 리소스 소비 큼. 복잡도 높음 |

## Consequences

### Positive
- macOS 14.0부터 14.4+ 전 범위 지원
- SCScreenshotManager 사용 가능한 환경에서는 더 나은 품질(Retina 2x 해상도 설정 가능)
- fallback 전략으로 SCK 실패 시에도 CGWindowList로 graceful degradation
- TaskGroup 병렬 캡처로 여러 window 동시 처리

### Negative
- 두 가지 코드 경로 유지 필요 (테스트 부담)
- Screen Recording 권한이 양쪽 API 모두 필요
- CGWindowListCreateImage의 동기 특성을 async context에 브릿징해야 함 → ADR-008 참조

### Unknown
- Apple이 CGWindowListCreateImage를 언제 실제로 제거할지
- macOS 15에서 SCScreenshotManager API 변경 가능성

## Retrospective

이중 구조는 약간의 코드 복잡도를 추가하지만, "deploy target 14.0 유지 + 최신 API 활용"이라는 두 목표를 동시에 달성하는 유일한 방법이었다. SCScreenshotManager의 `#available` 가드가 Swift에서 매우 깔끔하게 작동하므로, 실질적인 유지보수 부담은 크지 않다.
