# 시스템 구조와 데이터 흐름

## 앱과 서비스

```mermaid
flowchart TB
  UI["홈 · 탐색 · 발자취 · 통계 · 상세"] --> Store["TripStore / ChangeNotifier"]
  Store --> API["TripApi"]
  API <-->|HTTP JSON| Server["로컬 json-server"]
  Server <--> DB[".data/trips.json"]
  Store --> History["TripHistory → TripStatistics"]
  History --> Charts["숫자 카드 · fl_chart · 국가 순위"]
  History --> Map["방문 도시 표식 · flutter_map"]
  UI --> Search["DestinationSearch"]
  Search --> Local["기본 여행지 JSON"]
  Search --> Geo["Open-Meteo Geocoding"]
  Search --> Place["선택한 장소의 ID · 좌표"]
  Place --> Map
  Place --> Weather["WeatherService"]
  Weather --> Forecast["Open-Meteo Forecast"]
  Map --> OSM["OpenStreetMap 타일"]
  UI --> Theme["Appearance"]
  Theme <--> Pref["shared_preferences"]
```

`main.dart`에서 기본 여행지와 화면 설정을 먼저 읽고 MultiProvider를 구성한다. TripStore는 여행 원본, Appearance는 테마, WeatherService는 날씨 요청과 캐시를 담당한다. 탐색의 검색 상태는 해당 화면에 둔다. 지도 타일은 flutter_map이 직접 가져온다.

## 여행을 저장할 때

```mermaid
sequenceDiagram
  actor U as 사용자
  participant V as 여행 화면
  participant S as TripStore
  participant A as TripApi
  participant J as json-server
  U->>V: 추가·수정·삭제 확인
  V->>S: 검증한 변경 전달
  S->>A: 저장 중 상태 설정 후 요청
  A->>J: POST 또는 PUT 또는 DELETE
  alt 서버가 저장하고 응답 검증 통과
    J-->>A: 저장된 여행 또는 삭제 응답
    A-->>S: 확인된 결과
    S-->>V: 목록 변경, 통계 캐시 무효화, 구독 화면 갱신
  else 충돌, 시간 초과, 응답 불일치
    A-->>S: ApiException
    S-->>V: 이전 목록 유지, 오류 표시
    U->>V: 새로고침
    V->>S: reload
    S->>A: records
    A->>J: GET /items
  end
```

- GET은 10초, 변경은 20초 제한이다. POST는 같은 ID의 재등록을 막는다. PUT·DELETE에는 revision을 보내며 오래된 버전은 409로 거절한다. PATCH는 서버에서 지원하고 앱은 PUT으로 전체 여행을 보낸다.
- 여행 한 건에는 장소와 경유지, 사진, 계획, 기록, 후기와 즐겨찾기가 포함된다. 서버는 임시 파일에 쓴 뒤 교체한다. 연결이 끊겼을 때 서버에는 이미 저장됐을 수 있어 다시 읽은 뒤 재시도한다.
- 장소 검색은 전체에서 두 글자 이상 입력하고 400ms 뒤 요청한다. 이전 입력의 응답은 버린다. 검색과 날씨 HTTP 제한은 각각 8초다. 같은 좌표의 날씨 요청을 공유하고 성공 결과를 5분간 재사용한다.
- 오늘까지 출발한 여행을 출발 연도로 묶는다. 여행 횟수는 경유지와 무관하며 국가 순위는 여행별 국가 중복을 제거한다. 도시별로 묶은 자료 중 좌표가 있는 곳만 표식이 된다. 화면별 연도 선택은 독립적이다.

## 수업 기술과 코드 근거

| 기술 | 파일과 구현 | 역할 |
|---|---|---|
| StatelessWidget | `lib/main.dart` MidProjectApp | 테마와 앱 루트 구성 |
| StatefulWidget | `lib/app_shell.dart` AppShell | 방문한 탭과 돌아갈 순서 유지 |
| Future · async · await | `lib/api.dart` TripApi.records, write · `lib/trip_store.dart` reload, save | 서버 결과 확인 후 상태 갱신 |
| FutureBuilder | `lib/weather_card.dart` WeatherCard · `lib/travel_notes.dart` TravelNotesTimeline | 날씨와 기록의 비동기 결과 표시 |
| Form · validator | `lib/trip_editor.dart` TripEditor | GlobalKey로 필수 입력과 날짜 범위 검사 |
| Provider | `lib/main.dart`, `lib/screens/e_recommendations_dialog.dart` | 공유 여행·테마와 화면별 검색 상태 분리 |
| CRUD | `lib/api.dart`, `mock_server/server.js` | 여행 목록 조회, 생성, 교체, 삭제 |
| 외부 API | `lib/destination_search.dart`, `lib/api.dart`, `lib/interactive_map.dart` | 검색, 좌표별 예보, 지도 타일 |
| 저장과 예외 | `lib/trip_record.dart`, `lib/trip_store.dart`, `lib/design.dart` | 손상된 행 격리, 실패한 변경 보류, 기기별 테마 복원 |
| 통계 | `lib/trip_statistics.dart`, `lib/statistics_charts.dart`, `lib/screens/footprints.dart` | 같은 여행 자료에서 차트와 지도 생성 |

위 표는 소스 기준의 적용 내역이다. 기말 가이드 v2.2의 제출 항목별 확인 범위는 [발표 근거](evidence.md)에 정리했다.
