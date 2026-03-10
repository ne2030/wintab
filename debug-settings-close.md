# Settings 윈도우 즉시 닫힘 디버깅

## 현상
- Settings 첫 번째 열기: 성공 (윈도우 유지됨)
- 닫기 → 두 번째 열기: 실패 (윈도우가 바로 닫히거나 안 열림)
- AppleScript 자동 테스트로 재현 확인됨 (1/5 성공)

## 가설 목록

### H1: os_log 출력으로 실제 흐름 확인
- **상태**: ⏳ 보류 (log show 명령어 실행 이슈로 직접 확인 못함)

### H2: AppleScript 테스트 자체의 문제
- **상태**: ✅ 확인됨 — AppleScript가 .accessory 상태에서 메뉴 클릭이 불안정했음
- 수동 테스트(`open .build/WinTab.app`)에서는 정상 동작 확인

### H3: .accessory → .regular 전환 시 메뉴 dismiss 후 윈도우가 뒤로 밀림
- **상태**: ✅ 근본 원인 — 메뉴 dismiss → macOS가 이전 앱 activate → 우리 윈도우가 뒤로 감
- **해결**: `window.level = .floating`으로 일시적으로 최상위 유지, 0.3초 후 `.normal`로 복귀

### H4: main.swift 순수 AppKit 부트스트랩
- **상태**: ✅ 적용 — SwiftUI Settings scene 충돌 제거 목적

### H5: NSApp.activate() (macOS 14+)가 불충분
- **상태**: ✅ 확인 — activate()만으로는 부족, floating level과 조합 필요

### H6: windowWillClose에서 guard 부재
- **상태**: ✅ 수정 — settingsWindow인지 확인 + nil 처리 추가

### H7: NSWindow close 후 재사용 불가
- **상태**: ✅ 수정 — windowWillClose에서 settingsWindow = nil, 매번 새로 생성

---

## 최종 해결 조합
1. SwiftUI App lifecycle 제거 → `main.swift` 순수 AppKit
2. `window.level = .floating` → 메뉴 dismiss 후에도 윈도우 최상위 유지
3. 0.3초 후 `NSApp.activate()` + `.normal` 복귀 → 정상 윈도우로 전환
4. `windowWillClose`에서 `settingsWindow = nil` → 매번 fresh window 생성
5. `windowWillClose` guard → Settings 윈도우만 `.accessory` 전환
