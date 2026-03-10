# ADR-008: 비동기 브릿징 — withCheckedContinuation (DispatchSemaphore 제거)

- **Date**: 2026-03-07
- **Project**: WindowLens
- **Status**: accepted

## Context

`CGWindowListCreateImage`는 동기(synchronous) API이다. WindowLens의 ThumbnailService는 Swift Concurrency (`async/await`, `TaskGroup`)로 구조화되어 있으므로, 동기 API를 async context에서 호출하는 브릿징이 필요했다.

## Decision

**`withCheckedContinuation`**으로 GCD → Swift Concurrency 브릿징.

```swift
private func captureWithCGWindowList(_ window: WindowInfo) async -> NSImage? {
    await withCheckedContinuation { continuation in
        DispatchQueue.global(qos: .userInteractive).async {
            guard let cgImage = CGWindowListCreateImage(
                .null, .optionIncludingWindow, window.id,
                [.bestResolution, .boundsIgnoreFraming]
            ) else {
                continuation.resume(returning: nil)
                return
            }
            let image = NSImage(cgImage: cgImage, size: self.maxThumbnailSize)
            continuation.resume(returning: image)
        }
    }
}
```

## Alternatives Considered

| 대안 | 장점 | 탈락 이유 |
|------|------|-----------|
| `DispatchSemaphore.wait()` | GCD에서 오랫동안 쓰인 동기화 패턴. 코드 직관적 | **Swift Concurrency의 TaskGroup 내에서 deadlock 발생**. TaskGroup은 cooperative thread pool을 사용하는데, semaphore.wait()가 thread를 block하면 pool이 고갈되어 resume할 thread가 없음 → thread starvation deadlock |
| 단순 `Task { }` 래핑 | 가장 간단 | 동기 API를 그냥 Task에 넣으면 cooperative thread pool의 thread를 block하는 것은 동일한 문제 |
| Dispatch queue에서 직접 결과 반환 | GCD만 사용, concurrency 없음 | ThumbnailService 전체가 async/await로 설계됨. 일관성 파괴 |

## Consequences

### Positive
- Swift Concurrency와 완전 호환: cooperative thread pool을 block하지 않음
- continuation.resume()이 정확히 한 번 호출되는 것을 `withCheckedContinuation`이 런타임에 검증
- GCD의 별도 thread에서 동기 작업 수행 → main thread, cooperative pool 모두 block하지 않음

### Negative
- `withCheckedContinuation`의 boilerplate가 약간 있음 (closure 중첩)
- `withUnsafeContinuation` 대비 약간의 런타임 오버헤드 (resume 횟수 체크)

### Unknown
- 향후 CGWindowListCreateImage가 async 버전을 제공할 가능성 (그러면 이 브릿징 코드 제거 가능)

## Retrospective

**이것은 실제로 deadlock을 경험한 후 수정한 케이스다.**

최초 구현에서 `DispatchSemaphore`를 사용했다:
```swift
// 잘못된 코드 (deadlock 발생)
func captureWithCGWindowList(_ window: WindowInfo) async -> NSImage? {
    let semaphore = DispatchSemaphore(value: 0)
    var result: NSImage?
    DispatchQueue.global().async {
        result = // ... capture ...
        semaphore.signal()
    }
    semaphore.wait()  // ← 여기서 deadlock!
    return result
}
```

Swift Concurrency의 `TaskGroup`은 **cooperative thread pool**을 사용한다. 이 pool의 thread 수는 CPU 코어 수와 같다. `semaphore.wait()`는 현재 thread를 block하는데, TaskGroup의 여러 task가 동시에 semaphore를 wait하면 pool의 모든 thread가 block되어 signal()을 실행할 thread가 남지 않는다. 결과: **thread starvation deadlock**.

`withCheckedContinuation`은 현재 task를 suspend(block이 아닌 양보)하고, GCD thread에서 작업이 완료되면 continuation.resume()으로 task를 재개한다. cooperative pool의 thread를 소비하지 않으므로 deadlock이 발생하지 않는다.

**교훈**: Swift Concurrency 내에서 절대로 `DispatchSemaphore.wait()`, `NSLock.lock()` 등 thread-blocking 동기화를 사용하면 안 된다. 반드시 `withCheckedContinuation` / `withUnsafeContinuation`으로 브릿징해야 한다.
