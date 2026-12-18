# Travel Booklet v2 목표

여행을 계획하고 사진과 글을 남긴 뒤, 다녀온 곳을 지도와 통계로 돌아볼 수 있게 한다.

1. 여행지 검색 개선 — 세계 도시와 국가를 검색하고, 연결이 끊겨도 기본 도시를 선택할 수 있게 한다.
2. 지도 및 여행 정보 개선 — 선택한 좌표로 flutter_map, OpenStreetMap과 Open-Meteo 날씨를 연결한다. 타일 정책과 출처 표시를 지킨다.
3. 여행 기록 관리 개선 — Provider로 공유 상태를 관리하고 json-server에서 여행, 사진, 메모, 계획을 저장하고 다시 읽는다.
4. 여행 통계 시각화 개선 — 실제 여행 횟수와 방문 국가·도시 수를 기록 변경에 맞춰 갱신한다.

기말에는 연결 화면 5개 이상과 실제 동작 화면 3개 이상을 확인한다. 화면 전환, 비동기 HTTP, Provider, 폼 검증 등 수업 기술의 적용 위치와 검증 결과를 정리한다.

## 1단계 구조

```mermaid
flowchart LR
  A[여행 목록] --> B[여행 상세]
  A --> C[기록 모아보기]
  C --> B
  A --> E[여행지 추천]
  E --> S[Provider / DestinationSearch]
  S --> D[기본 여행지 JSON]
  S --> G[Open-Meteo Geocoding]
  A --> J[읽기 전용 json-server]
  B --> J
  E --> T[여행 편집기]
  T --> A
```

## 검색 데이터 흐름

```mermaid
sequenceDiagram
  participant E as 추천 창
  participant S as 검색 상태
  participant G as Open-Meteo
  E->>S: 검색어와 테마
  S-->>E: 기본 목록과 입력 안내
  opt 전체 테마, 유효한 입력
    S->>G: 400ms 후 GET
    G-->>S: 검색 결과 또는 오류
    S-->>E: 최신 요청만 반영, 실패 시 기본 목록과 재시도
  end
  E->>E: 선택한 위치를 편집기로 전달
```

저장하면 현재 세션의 Item에 위치가 남는다. 지도와 통계는 여행 시작일과 삭제 여부를 확인한 뒤 같은 위치 정보를 읽는다. 국가만 선택한 경우 도시 수에 포함하지 않는다.
