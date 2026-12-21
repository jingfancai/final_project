# Travel Booklet v2 작업 규칙

GAI3008-01 개인 기말 프로젝트다. 중간 프로젝트는 별도로 보존한다. 기말 가이드 v2.2의 흐름 기준은 연결된 화면 5개 중 3개 이상이 실제로 동작하는 것이다. 수업 기술 4개 이상은 내부 점검 목표다. 제출 전 docs/evidence.md의 미확인 항목을 검토한다.

## 파일을 찾는 순서

- `lib/main.dart`에서 Provider 범위와 초기화를, `app_shell.dart`에서 탭 이동을 확인한다. 홈·탐색·발자취·통계와 공통 상세는 `lib/screens/`에 있다.
- `lib/design.dart`와 `editorial.dart`의 테마와 공통 요소를 재사용한다. 화면 주석의 요소 번호와 P01–P10은 `docs/디자인가이드.md` 표와 함께 관리한다. 표 형식은 `test/prototype_contract_test.dart`가 검사한다.
- `lib/trip_store.dart`의 공유 여행 상태와 `trip_record.dart`의 저장 형식을 확인한다. 화면 안의 일시적 선택은 setState로 처리한다. 발자취와 통계는 같은 TripHistory를 사용한다.
- 앱 HTTP 요청은 `lib/api.dart`에 모은다. API_BASE와 기존 http 클라이언트를 사용한다. 지도 타일은 flutter_map에서 처리한다. 외부 서비스의 출처 표시와 사용 정책을 지킨다.
- 로컬 쓰기 서버는 `mock_server/server.js`다. `mock_server/api/server.js`는 읽기 전용 예시다. Firebase를 도입하지 않는다.

## 변경과 검증

1. 브랜치·기준 커밋·작업 트리를 확인하고 기존 변경을 보존한다. 요청 범위만 수정한다.
2. 로딩·빈 결과·오류·재시도·성공을 구분한다. 저장 응답을 확인한 뒤 공유 상태를 바꾸고 재조회로 검증한다. 이전 버전의 데이터와 좌표 없는 도시도 검사한다.
3. [README](README.md)의 관련 검사를 실행한다. 전체 검사는 Mac에서 `bash tool/phase6.sh`로 실행한다. 테스트는 임시 DB를 사용하고 실제 여행 파일에 쓰지 않는다.
4. 실제 결과와 미실행 이유를 `docs/development_log.md`, `docs/test_report.md`에 남기고 AI 활용은 `docs/ai_log.md`에 기록한다. 빌드, 설치, 기기 실행을 구분한다.
5. 개인정보·실사진·키·캐시·빌드 결과를 제외한다. Git 작성자와 대상 브랜치를 확인하고 승인받은 범위에서만 커밋·푸시한다. 별도 요청 없이 병합하거나 v2.0 태그를 만들지 않는다.

## 과정 기록과 목표 점검

- 시작할 때 docs/goal.md와 docs/menu.md를 읽고 git log --oneline -10과 docs/progress.md를 대조한다. 남은 일 세 가지를 작은 순서로 제안해 이번 작업 하나를 정한다.
- 코드 변경 후 flutter analyze → flutter test → 대상별 flutter build 순서로 검증한다. 오류가 있거나 검증이 끝나지 않으면 커밋을 보류한다. 오류를 먼저 고치고 재검사한다. 검증하지 못한 항목은 통과로 기록하지 않는다.
- 검증한 변경 한 가지씩 무엇을 왜 바꿨는지 커밋한다. 마지막 줄은 실제 작업에 따라 `AI: <도구> / 받아들임: … / 고침: … / 버림: …`으로 남긴다.
- 커밋마다 docs/progress.md 아래에 날짜, 커밋 해시, 무엇, 막힌 것을 한 줄 추가한다. 기존 이력은 보존하고 강제 푸시나 이력 재작성으로 과거 기록을 바꾸지 않는다.
- 마칠 때 docs/goal.md의 상태를 확인하고 발표에서 설명할 근거 한 가지를 docs/evidence.md에 남긴다. 승인된 작업 범위에서 커밋과 푸시를 마친다.
