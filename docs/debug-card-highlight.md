# WindowCardView 하이라이트 불일치 디버깅

## 문제
파란 선택 테두리가 썸네일보다 훨씬 크게 렌더링됨.
내부에 세 영역이 보임: 실제 창 + 회색 영역 + 빈 영역

## 원인 분석

### 레이아웃 구조 (원본)
```
ZStack ← 선택 테두리 여기
  ├─ RoundedRectangle (16:10, .fit)     ← 회색 placeholder (카드 크기 결정)
  └─ Image (.fit, cornerRadius: 6)       ← 비율 유지 → 갭 발생
```

### 핵심 원인
`.aspectRatio(contentMode: .fit)`이 이미지의 원래 비율을 유지하면서 container 안에 맞추므로,
16:10이 아닌 창의 경우 회색 여백이 발생. 선택 테두리는 ZStack 전체(= 16:10)를 감쌈.

## 실험

### 실험 1: `.fit` → `.fill` + `.clipShape`
- 변경:
  - `Image.aspectRatio(contentMode: .fit)` → `.fill`
  - `Image.cornerRadius(6)` 제거
  - ZStack에 `.clipShape(RoundedRectangle(cornerRadius: 8))` 추가
  - `.frame(maxWidth:maxHeight:)` 사용하지 않음 (ZStack 크기를 placeholder가 결정하도록)
- 결과: **성공** — 썸네일이 카드를 완전히 채움, 회색 갭 사라짐, 선택 테두리가 썸네일과 일치
- 부작용: 썸네일 가장자리가 약간 잘리지만 macOS Cmd+Tab과 동일한 방식

### 주의: `.frame(maxWidth: .infinity)` 금지
이전 시도에서 `.fill`과 함께 `.frame(maxWidth: .infinity, maxHeight: .infinity)`를 사용했더니
Image가 LazyVGrid 셀 전체 높이로 확장되어 ZStack이 placeholder보다 커지는 문제 발생.
`.fill`만 사용하면 ZStack의 proposed size(= placeholder 16:10)를 기준으로 채움.
