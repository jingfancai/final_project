# Travel Booklet v2 작업 규칙

GAI3008-01 개인 기말 프로젝트다. 중간 프로젝트는 별도로 보존한다. 기존 기록에 적힌 연결 화면 5개 이상, 실제 동작 화면 3개 이상, 수업 기술 4개 이상은 프로젝트의 내부 점검 목표다. 기말 안내 원문과 대조하기 전에는 공식 요건으로 단정하지 않는다.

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
