# ADR-001: 핫키 선택 — Option + `

- **Date**: 2026-03-07
- **Project**: WindowLens
- **Status**: accepted

## Context

WindowLens는 modifier-held transient UI 패턴(Cmd+Tab과 동일)을 사용한다. 사용자가 modifier를 누른 채 overlay를 보고, trigger key를 반복해서 순환하고, modifier를 떼면 선택이 확정된다. 이 패턴에 맞는 핫키 조합을 정해야 했다.

요구사항:
- 왼손만으로 조작 가능 (오른손은 마우스 사용 가능)
- macOS 기본 단축키와 충돌하지 않을 것
- 기능적 의미가 직관적일 것 (window switching과 연결)
- 반복 입력이 편할 것

## Decision

**`Option + `` (백틱, keycode 50)**을 기본 핫키로 채택했다.

## Alternatives Considered

| 대안 | 장점 | 탈락 이유 |
|------|------|-----------|
| `Cmd + Ctrl + `` | 충돌 가능성 낮음 | 세 키 동시 입력이 불편. 특히 Ctrl 위치가 어색하여 왼손만으로 반복 입력하기 힘듦 |
| `Cmd + '` (작은따옴표) | 비교적 덜 쓰이는 조합 | 두 손으로 쳐야 함. 오른손이 키보드에 묶여 마우스를 못 씀 |
| `Cmd + `` (기본 덮어쓰기) | 기존 macOS 단축키와 동일 위치라 학습 비용 0 | 윈도우 2-3개일 때는 기본 `Cmd+``의 순차 전환이 더 빠름. 기존 기능을 빼앗으면 안 됨 |

## Consequences

### Positive
- 왼손 엄지(Option) + 검지(`) 조합으로 한 손 조작 완벽 지원
- `Cmd + ``(macOS 기본 window 순환)과 의미적으로 연결되면서 충돌 없음
- Option은 modifier-held 패턴에 적합 (Cmd+Tab이 Cmd를 쓰듯)
- 백틱 반복 입력이 물리적으로 편함 (키보드 좌상단, 짧은 이동 거리)

### Negative
- `Option + ``는 macOS에서 dead key로 동작하여 특수문자(`)를 입력하는 용도로 쓰이는 경우가 있음 (영어 키보드에서 악센트 입력)
- 일부 앱에서 이 조합을 쓸 수 있음 (드물지만 가능)

### Unknown
- 한국어 키보드 레이아웃에서의 호환성 추가 검증 필요
- 사용자 커스텀 핫키 설정 기능은 MVP 이후 추가 예정

## Retrospective

Option + `는 사용자(프로젝트 오너)가 직접 여러 조합을 손으로 쳐보며 선택한 결과다. `Cmd+'`를 처음 제안받았지만 "두 손으로 쳐야 해서 마우스를 못 쓴다"는 피드백으로 즉시 탈락. `Cmd+``덮어쓰기는 "2-3개일 때는 기본이 더 편하다"는 판단으로 공존 결정. 결과적으로 ergonomics(한 손 조작)와 기존 습관 보존이 핵심 판단 기준이었다.
