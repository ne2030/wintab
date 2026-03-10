# ADR-004: UI 프레임워크 — SwiftUI + NSPanel 하이브리드

- **Date**: 2026-03-07
- **Project**: WindowLens
- **Status**: accepted

## Context

Overlay UI를 구현해야 한다. Mission Control 스타일의 grid에 window thumbnail과 context name을 보여주는 뷰. macOS 14.0이 타겟이므로 SwiftUI와 AppKit 모두 사용 가능하다.

핵심 제약: overlay window는 `.nonactivatingPanel`이어야 하며(ADR-002), 이는 `NSPanel`(AppKit) 레벨에서만 설정 가능하다. 따라서 순수 SwiftUI만으로는 불가능하고, 최소한 window 컨테이너는 AppKit이어야 한다.

## Decision

**AppKit NSPanel(컨테이너) + SwiftUI(콘텐츠)** 하이브리드 구조 채택.

- `OverlayWindow`: NSPanel 서브클래스 — `.nonactivatingPanel`, level `.screenSaver`, `canBecomeKey = true`
- `OverlayView`: SwiftUI — `LazyVGrid`, `VisualEffectBackground(.hudWindow)`, `WindowCardView`
- 연결: `NSHostingView(rootView: OverlayView(viewModel:))`를 NSPanel의 `contentView`로 설정

## Alternatives Considered

| 대안 | 장점 | 탈락 이유 |
|------|------|-----------|
| 순수 AppKit (NSCollectionView) | NSPanel과 자연스럽게 통합. 키보드 이벤트 처리 직접 가능 | UI 코드량이 SwiftUI 대비 3-5배. 레이아웃(LazyVGrid 같은 adaptive grid)을 수동 구현해야 함. 개발 속도 저하 |
| 순수 SwiftUI (Window scene) | 가장 모던한 접근. 코드 간결 | `.nonactivatingPanel` 스타일을 SwiftUI Window에 적용할 수 없음. 핵심 요구사항(focus 비탈취) 충족 불가 |

## Consequences

### Positive
- SwiftUI의 선언적 UI로 overlay 레이아웃 빠르게 구현 (LazyVGrid, ForEach, @ObservedObject)
- NSPanel로 window 레벨 제어 완전히 장악
- `VisualEffectView(.hudWindow)`로 macOS 네이티브 반투명 배경 손쉽게 적용
- `@Published` + `@ObservedObject`로 ViewModel → View 바인딩 자동화

### Negative
- SwiftUI TextField(rename 기능)가 NSPanel 내에서 키보드 포커스를 직접 받지 못함 → HotkeyService에서 이벤트를 캡처하여 ViewModel 상태로 우회
- NSHostingView 래핑 레이어 추가
- SwiftUI와 AppKit 생명주기 혼합으로 디버깅 복잡도 약간 증가

### Unknown
- macOS 15+에서 SwiftUI가 `.nonactivatingPanel` 스타일을 지원할 경우, 순수 SwiftUI로 마이그레이션 가능할 수 있음

## Retrospective

이 결정은 사실상 선택지가 하나였다. `.nonactivatingPanel`이 NSPanel에서만 가능하므로 AppKit 컨테이너는 필수이고, 그 안에 넣을 UI는 SwiftUI가 개발 효율 면에서 압도적이었다. 하이브리드의 접합 부분(NSHostingView)에서 약간의 불편함이 있지만, 전체적으로 올바른 선택이었다.
