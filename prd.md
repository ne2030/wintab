# WindowLens — Product Spec v2

---

## 1. Problem

macOS에서 같은 애플리케이션의 여러 window를 빠르게 전환하기 어렵다.

**현재 방식의 한계**

| 방식 | 한계 |
|------|------|
| `Cmd + `` | 순차 이동만 가능. 2-3개면 충분하지만 그 이상은 비효율적 |
| Mission Control | 전체 앱 window가 섞여 있어 원하는 걸 찾기 어려움 |
| AltTab | 앱 중심 전환. 같은 앱 내 윈도우 구분이 약함 |

**실제 사용 패턴** — 개발자, 지식 노동자는 같은 앱에서 여러 window를 동시에 쓴다.

- Visual Studio Code window 여러 개 (프로젝트별)
- Zed project별 window
- Obsidian vault/note별 window

→ 같은 앱 내 window를 **맥락(context) 기반으로 한눈에 보고 선택**하고 싶다.

---

## 2. Solution

**현재 활성 앱의 window만 보여주는 Mission Control + context 기반 naming**

Cmd+Tab과 동일한 인터랙션 패턴(modifier-held transient UI)으로, 기존 macOS 사용 습관을 그대로 활용한다.

```
Option + `  (modifier 누른 채)
     ↓
현재 앱 window만 overlay grid 표시
     ↓
각 window = thumbnail + context name
     ↓
keyboard / mouse로 선택
     ↓
Option 키 떼면 즉시 focus
```

---

## 3. UX

### 3.1 Hotkey

**기본: `Option + `` (백틱)**

- 왼손만으로 조작 가능 → 오른손 마우스 사용 가능
- `Cmd + ``(macOS 기본 윈도우 순환)과 의미적으로 연결되면서 충돌 없음
- 설정에서 사용자가 변경 가능

> `Cmd + ``는 덮어쓰지 않는다. 윈도우가 2-3개일 때는 순차 전환이 더 빠르므로 공존시킨다.

### 3.2 Overlay 동작

Cmd+Tab과 동일한 인터랙션 패턴 (modifier-held transient UI):

| 입력 | 동작 |
|------|------|
| `Option` 누르고 있는 동안 | overlay 유지 |
| `` ` `` 반복 | 다음 윈도우로 하이라이트 이동 |
| 방향키 `← → ↑ ↓` | 그리드 내 이동 |
| number keys `1-9` | 해당 번호 윈도우 즉시 선택 |
| 마우스 클릭 | 해당 윈도우 선택 |
| `Option` 키 떼기 | 현재 하이라이트된 윈도우로 focus, overlay 닫힘 |
| `ESC` | overlay 닫힘, 기존 포커스 유지 (전환 안 함) |

### 3.3 Overlay UI

Mission Control 스타일 grid. 반투명 배경 위에 윈도우 카드 배치.

```
┌─────────────────┐  ┌─────────────────┐
│                  │  │                  │
│   [thumbnail]    │  │   [thumbnail]    │
│                  │  │                  │
│ 1  backend-api   │  │ 2  frontend-ui   │
└─────────────────┘  └─────────────────┘

┌─────────────────┐
│                  │
│   [thumbnail]    │
│                  │
│ 3  research      │
└─────────────────┘
```

**카드 정보**: thumbnail, context name, number key 표시, app icon

### 3.4 Edge Cases

| 상황 | 동작 |
|------|------|
| 윈도우 1개 | 그리드 미표시. toast 알림 "No other windows" 0.5초 후 사라짐 |
| 윈도우 0개 | 아무 반응 없음 |
| 멀티 디스플레이 | 현재 포커스된 앱이 있는 모니터에 overlay 표시 |

---

## 4. Smart Window Naming

우선순위 (위에서부터 적용):

| 순위 | 소스 | 설명 |
|------|------|------|
| 1 | User alias | 사용자가 직접 지정한 이름 |
| 2 | Rule-based | 앱별 규칙으로 자동 생성 |
| 3 | Window title | OS에서 제공하는 window title 그대로 |

### Rule-based naming

| 앱 | 규칙 | 예시 |
|----|------|------|
| VSCode | workspace name + active file | `backend-api · routes.ts` |
| Zed | project folder | `zed · monorepo/web` |
| Obsidian | vault name + active note | `research · ai-agents.md` |
| 기타 앱 | (규칙 없음 → window title fallback) | — |

### LLM Label (향후 확장, MVP 제외)

- 로컬 LLM(3B-7B)이 window context 요약
- input: window title, recent file, project path, app type
- output: 짧은 label (e.g. `backend-api`)
- 캐시 기반, trigger: window title changed / file changed / manual rename

---

## 5. Core Features (MVP)

| # | 기능 | 설명 |
|---|------|------|
| 1 | Active App Window Grid | 현재 앱 window만 표시 |
| 2 | Window Thumbnail | 실시간 preview |
| 3 | Keyboard Navigation | `` ` `` 반복 순차 이동, 방향키, number keys |
| 4 | Alias System | `Cmd+R`로 window 이름 지정 |
| 5 | Context Memory | 최근 사용 순 정렬 |

### Context Memory 상세

- **정렬**: 최근 사용 순 (Cmd+Tab과 동일)
  - 직전에 떠났던 윈도우가 항상 첫 번째
  - 두 윈도우 왔다갔다 하는 패턴에 최적
- **저장**: `~/Library/Application Support/WindowLens/memory.json`
- **데이터**: `{ windowID: { lastUsed, useCount, alias } }`
- **정리**: 30일 미사용 윈도우 자동 삭제

### MVP 제외 항목

- Fuzzy search (윈도우 7개 이상일 때 유용, 추후 추가)
- LLM label

---

## 6. Architecture

| 영역 | 기술 |
|------|------|
| Window discovery | `CGWindowListCopyWindowInfo` — `ownerPID == frontmost app`으로 필터 |
| Window preview | `ScreenCaptureKit` 또는 `CGWindowListCreateImage` |
| Overlay UI | SwiftUI + AppKit overlay window |
| Modifier 감지 | `NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged)` |
| Hotkey trigger | Carbon hotkey 또는 MASShortcut |

---

## 7. Permissions

| 권한 | 용도 |
|------|------|
| Accessibility | window 목록 조회, global hotkey |
| Screen Recording | window thumbnail 캡처 |

---

## 8. Target Users

**Primary**: developers, researchers, knowledge workers

**Heavy window users**: VSCode, Zed, Obsidian, Chrome 등에서 같은 앱 윈도우를 4개 이상 동시에 사용하는 사람

---

## 9. Success Metric

| 지표 | 목표 |
|------|------|
| Window switching time | < 1 second |
| 사용자가 원하는 윈도우를 한눈에 식별 | thumbnail + context name으로 해결 |

---

## 10. Distribution

| 방식 | 상세 |
|------|------|
| 1차 | DMG — GitHub Releases에 배포 |
| 2차 | Homebrew Cask (`brew install --cask windowlens`) |
| App Store | 제외. Sandbox 제한으로 Accessibility/Screen Recording 권한 사용 어려움 |
| 코드사이닝 | 초기 미서명 (사용자가 시스템 설정 → 보안에서 허용). 추후 Apple Developer 계정으로 서명 추가 |
