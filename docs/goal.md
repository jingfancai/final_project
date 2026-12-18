# Travel Booklet v2 목표

여행을 계획하고 사진과 글을 남긴 뒤, 다녀온 곳을 지도와 통계로 돌아볼 수 있게 한다.

1. 여행지 검색 개선 — 세계 도시와 국가를 검색하고, 연결이 끊겨도 기본 도시를 선택할 수 있게 한다.
2. 지도 및 여행 정보 개선 — 선택한 좌표로 flutter_map, OpenStreetMap과 Open-Meteo 날씨를 연결한다. 타일 정책과 출처 표시를 지킨다.
3. 여행 기록 관리 개선 — Provider로 공유 상태를 관리하고 json-server에서 여행, 사진, 메모, 계획을 저장하고 다시 읽는다.
4. 여행 통계 시각화 개선 — 실제 여행 횟수와 방문 국가·도시 수를 기록 변경에 맞춰 갱신한다.

기말에는 연결 화면 5개 이상과 실제 동작 화면 3개 이상을 확인한다. 화면 전환, 비동기 HTTP, Provider, 폼 검증 등 수업 기술의 적용 위치와 검증 결과를 정리한다.

## 2단계 시스템 구조

```mermaid
flowchart LR
  A[여행 목록] --> B[여행 상세]
  A --> C[기록 모아보기]
  C --> B
  A --> E[여행지 추천]
  E --> S[Provider · DestinationSearch]
  S --> D[기본 여행지 JSON]
  S --> G[Open-Meteo Geocoding]
  A --> J[읽기 전용 json-server]
  B --> J
  E --> T[여행 편집기]
  T --> A
  T --> P[PlaceInfo · 선택 좌표]
  B --> P
  P --> M[VisitedPlacesMap]
  C --> M
  M --> F[Provider · TileFactory]
  F --> O[flutter_map · OpenStreetMap]
  M --> L[기본 세계 지도]
  P --> W[WeatherCard · FutureBuilder]
  W --> V[Provider · WeatherService]
  V --> H[Open-Meteo Forecast]
```

## 검색부터 여행 추가까지

```mermaid
sequenceDiagram
  participant U as 사용자
  participant S as 검색 상태
  participant G as 검색 API
  participant T as 여행 편집기
  participant M as 지도
  participant W as 날씨 서비스
  participant H as 날씨 API
  U->>S: 도시 검색
  S-->>U: 기본 목록
  S->>G: 400ms 후 검색
  G-->>S: 위치 ID, 국가, 행정구역, 좌표
  S-->>U: 최신 결과만 표시
  U->>T: 여행지 선택
  par 지도
    T->>M: 선택한 위도와 경도
    M-->>U: 지도와 표식 또는 기본 지도
  and 날씨
    T->>W: 같은 위도와 경도
    opt 진행 중인 요청과 유효한 캐시가 없을 때
      W->>H: 현지 시각 기준 오늘과 이후 7일
      H-->>W: 현재 날씨와 일별 예보
    end
    W-->>U: 현재 선택에 대한 날씨 또는 재시도
  end
  U->>T: 날짜와 제목 확인 후 여행 추가
```

여행을 저장하면 세션의 Item에 위치가 남는다. 위치를 바꾸면 지도 카메라가 이동하고 날씨 카드는 새 요청만 구독한다. 여행 날짜는 현재 날씨 조회에 사용하지 않는다. 회고 지도와 통계는 여행 시작일과 삭제 여부를 확인하고 같은 도시의 여행을 묶는다. 국가만 선택하면 도시 수에 포함하지 않는다.
