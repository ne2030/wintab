# TN-001: 썸네일 없는 overlay가 잠깐 보이는 버그 수정

- **Date**: 2026-03-08
- **Project**: WindowLens
- **Type**: Bug Fix + Performance Optimization
- **Related**: [ADR-009: 썸네일 캐시 전략](../adr/ADR-009-thumbnail-cache-strategy.md)

## 증상

Option+` 핫키로 overlay를 열면:
1. 썸네일 없이 작은 크기로 패널이 잠깐 나타남 (placeholder 아이콘만 표시)
2. 0.2~0.5초 후 썸네일이 로드되면서 패널 크기가 바뀜
3. **매번** 반복됨 (캐시가 동작하지 않음)

## 원인 분석

3가지 원인이 복합적으로 작용:

### 1. 패널이 썸네일보다 먼저 표시됨
```swift
// 기존 코드 (OverlayViewModel.showOverlay)
windows = discovered
isVisible = true
panel.orderFrontRegardless()  // ← 여기서 패널이 바로 뜸

Task {
    let thumbnails = await thumbnailService.captureThumbnails(...)  // ← 이후에 캡처
    // ... update thumbnails
}
```
패널 생성과 표시가 동기적으로 즉시 실행되고, 썸네일 캡처는 `Task`(async)로 나중에 실행. SwiftUI가 thumbnail이 nil인 상태를 먼저 렌더링.

### 2. 매번 캐시를 삭제함
```swift
func hideOverlay() {
    // ...
    thumbnailService.clearCache()  // ← overlay 닫을 때마다 전체 캐시 삭제
}
```
`NSCache`에 저장한 썸네일을 overlay를 닫을 때마다 전부 삭제. 다음 activation에서 반드시 다시 캡처해야 함.

### 3. OverlayView의 `.fixedSize()`
```swift
.frame(maxWidth: 600, maxHeight: 550)
.fixedSize()  // ← 콘텐츠 크기에 맞춰 패널 크기 변동
```
썸네일 유무에 따라 WindowCardView의 intrinsic size가 달라지고, `.fixedSize()`가 이를 반영하여 패널 크기가 변함.

## 수정 내용

### Fix 1: 썸네일 캡처 후 패널 표시
```swift
func showOverlay() -> Int {
    // ... 동기: window 발견, naming, sorting
    windows = discovered  // HotkeyService가 windowCount 필요하므로 즉시 설정

    Task { @MainActor in
        let thumbnails = await thumbnailService.captureThumbnails(for: discovered)
        // ... update thumbnails

        guard self.isVisible else { return }  // 캡처 중 취소 보호

        let panel = OverlayWindow(...)
        panel.orderFrontRegardless()  // ← 썸네일 준비 후에만 표시
        self.overlayWindow = panel
    }
    return count  // HotkeyService에 동기적으로 반환
}
```

### Fix 2: 캐시 유지
```swift
func hideOverlay() {
    // thumbnailService.clearCache() 제거
    // NSCache가 메모리 압박 시 자동 eviction 처리
}
```

### Fix 3: 시간 기반 캐시 invalidation
캐시를 삭제하지 않되, 5초 이상 된 썸네일은 재캡처하여 최신 상태 반영.
→ 상세: [ADR-009](../adr/ADR-009-thumbnail-cache-strategy.md)

## 변경 파일

| 파일 | 변경 |
|------|------|
| `OverlayViewModel.swift` | showOverlay() 리팩토링 — 썸네일 후 패널 표시, 반환값 추가 |
| `OverlayViewModel.swift` | hideOverlay()에서 clearCache() 제거 |
| `ThumbnailService.swift` | CachedThumbnail 래퍼 추가 (timestamp 기반 invalidation) |
| `AppDelegate.swift` | showOverlay() 반환값으로 windowCount 설정 |

## 검증

- `swift build` 성공 (warning만 존재, 에러 없음)
- 기존 deprecation warning (CGWindowListCreateImage)과 Sendable warning은 변경 없음

## 교훈

- **async 전환의 side effect**: 동기 함수를 async로 바꾸면 호출자가 의존하던 동기적 상태 설정이 깨질 수 있다. `showOverlay()`의 반환값으로 우회.
- **NSCache를 믿어라**: NSCache는 메모리 압박 시 자동으로 항목을 삭제한다. 수동 `clearCache()`는 대부분 불필요하며, 오히려 성능을 해친다.
- **"매번 새로 가져오기" vs "적절히 캐싱"**: window 내용은 수초 내에 바뀌지 않으므로, 5초 TTL이면 충분하다.
