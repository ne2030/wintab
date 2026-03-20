# ADR-010: 오버레이 배경 렌더링 — Glassmorphism

- **Date**: 2026-03-15
- **Project**: WindowLens
- **Status**: investigating (미해결)

## Context

오버레이 배경을 macOS Cmd+Tab 수준의 frosted glass 효과로 만들고자 했다.
현재는 `NSVisualEffectView(.hudWindow, .behindWindow)`를 사용 중인데, 불투명하다는 피드백.

## 시도한 접근들과 결과

### 1. NSVisualEffectView material 변경
- `.hudWindow` → `.fullScreenUI` → `.underWindowBackground` → `.popover`
- **결과**: 모든 material이 system-controlled opacity. 투명도 커스텀 불가.
- **교훈**: material은 Apple이 정한 외관을 따르며, 개발자가 alpha를 조절할 수 없다.

### 2. NSVisualEffectView.alphaValue 직접 설정
- `makeNSView`에서 `view.alphaValue = 0.65` 설정
- **결과**: 효과 없음. SwiftUI의 NSViewRepresentable가 update cycle에서 리셋하는 것으로 추정.
- `updateNSView`에서도 재설정 시도 → 여전히 효과 없음.
- **교훈**: SwiftUI가 관리하는 NSView의 속성은 직접 제어가 불안정하다.

### 3. SwiftUI .opacity() modifier
- `VisualEffectBackground().opacity(0.7)`
- **결과**: 효과 없음. NSVisualEffectView는 window server 레벨에서 자체 합성하므로 SwiftUI opacity가 material에 영향 안 줌.
- **교훈**: NSViewRepresentable에 SwiftUI modifier를 적용하면, modifier는 SwiftUI wrapping layer에만 적용된다.

### 4. Window alphaValue
- `overlayPanel.alphaValue = 0.85`
- **결과**: 동작하지만, 콘텐츠(썸네일, 텍스트) 전체가 투명해짐. 배경만 투명하게 하는 것이 아님.
- **교훈**: window alpha는 glassmorphism에 부적합. 배경만 선택적으로 투명하게 해야 한다.

### 5. CALayer.backgroundFilters + CIGaussianBlur
- NSView에 `layerUsesCoreImageFilters = true`, `layer.backgroundFilters = [CIGaussianBlur]`
- **결과**: NSScreenSaverWindowLevel에서 blur가 동작하지 않음. 반투명 backgroundColor만 보임.
- **교훈**: backgroundFilters는 deprecated 경향이며, 높은 window level에서 신뢰할 수 없다.

### 6. NSVisualEffectView를 수동 서브뷰로 (유망)
- container NSView 안에 NSVisualEffectView를 addSubview
- subview의 alphaValue를 직접 설정 (SwiftUI가 리셋 못함)
- **결과**: alphaValue가 유지됨. 밝은 배경(Finder)에서 blur+투명 확인.
- **미확인**: 유저가 "여전히 검은색"이라고 함. 추가 검증 필요.
- **교훈**: SwiftUI가 관리하지 않는 수동 서브뷰에서는 alphaValue가 작동한다.

## 미확인 사항

- [ ] 접근 6이 모든 배경(밝은/어두운)에서 동작하는지 확인
- [ ] NSScreenSaverWindowLevel에서 .behindWindow 블러가 실제로 하위 윈도우를 합성하는지
- [ ] window level을 낮추면 (NSFloatingWindowLevel 등) blur가 개선되는지, 대신 다른 앱이 위에 올 수 있는지
- [ ] macOS Cmd+Tab이 내부적으로 어떤 API를 사용하는지 (private framework?)

## 현재 코드 상태

```swift
// OverlayView.swift — 원본 (아직 미수정)
struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }
}
```

## 다음 단계

1. 접근 6 (수동 서브뷰)을 정식으로 적용하고, 다양한 배경에서 스크린샷 검증
2. window level과 blur 관계를 실험으로 확인
3. Apple developer forums / StackOverflow에서 NSScreenSaverWindowLevel + NSVisualEffectView 조합 사례 조사
