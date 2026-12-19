import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mid_project_template/api.dart';
import 'package:mid_project_template/destination_search.dart';
import 'package:mid_project_template/destinations.dart';
import 'package:mid_project_template/models.dart';
import 'package:mid_project_template/screens/a_list_screen.dart';
import 'package:mid_project_template/screens/e_recommendations_dialog.dart';
import 'package:mid_project_template/trip_insights.dart';

// Synthetic fixtures for protocol tests only.
Map<String, Object> city(int id, String region) => {
  'id': id,
  'name': 'Springfield',
  'country': '미국',
  'country_code': 'US',
  'admin1': region,
  'latitude': 35 + id,
  'longitude': -90,
  'feature_code': 'PPL',
};
MockClient fixture(Object body) => MockClient((request) async {
  expect(request.method, 'GET');
  expect(request.url.host, 'geocoding-api.open-meteo.com');
  expect(request.url.path, '/v1/search');
  expect(request.url.queryParameters['name'], 'Springfield');
  expect(request.url.queryParameters['language'], 'ko');
  return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
});
Future<List<DestinationInfo>> search(Object body) =>
    geocode(' Springfield ', client: fixture(body));

void main() {
  test('English lookup requests English names and preserves IDs', () async {
    final client = MockClient((request) async {
      expect(request.url.queryParameters['language'], 'en');
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'results': [city(2, 'B'), city(1, 'A')],
          }),
        ),
        200,
      );
    });
    final result = await geocode('Springfield', client: client, english: true);
    expect(orderedPlaces(result, english: true).map((p) => p.geoId), [1, 2]);
  });
  testWidgets('empty Chinese query results retry using the English alias', (
    t,
  ) async {
    final calls = <String>[];
    final place = DestinationInfo('CN', '중국', const [
      'Qingdao',
      '칭다오',
    ], photoUrl: defaultTripPhoto);
    final state = DestinationSearch(
      lookup: (q) async {
        calls.add(q);
        return q == 'Qingdao' ? [place] : [];
      },
    );
    addTearDown(state.dispose);
    for (final query in ['青岛', '青島市']) {
      calls.clear();
      state.update(query, '전체');
      await t.pump(const Duration(milliseconds: 400));
      expect(calls, [query, 'Qingdao']);
      expect(state.remote.single, same(place));
      expect(state.query, query);
    }
  });
  testWidgets('a direct match never triggers a second query', (t) async {
    final calls = <String>[];
    final place = DestinationInfo('CN', '중국', const [
      'Qingdao',
      '칭다오',
    ], photoUrl: defaultTripPhoto);
    final state = DestinationSearch(
      lookup: (q) async {
        calls.add(q);
        return [place];
      },
    );
    addTearDown(state.dispose);
    state.update('青岛', '전체');
    await t.pump(const Duration(milliseconds: 400));
    expect(calls, ['青岛']);
    expect(state.remote.single, same(place));
  });

  test(
    'same name retains separate region, identity and map coordinates',
    () async {
      final places = await search({
        'results': [city(1, 'A'), city(2, 'B'), city(1, 'A')],
      });
      expect(places.map((p) => p.region), ['A', 'B']);
      expect(places.first.countryName, '미국');
      expect(places.first.longitude, -90);
      final trips = [
        for (final p in places)
          Item(
            id: p.geoId!,
            title: 'Trip',
            subtitle: '',
            image: '',
            destination: p.cityName,
            selectedPlace: p,
            startDate: '2020-01-01',
            endDate: '2020-01-02',
          ).copyWith(favorite: true),
      ];
      expect(visitedCities(trips, DateTime(2026)), hasLength(2));
      expect(trips.first.destinationInfo!.latitude, 36);
      expect(
        trips.first.copyWith(destination: 'Tokyo').inferredCountryCode,
        'JP',
      );
    },
  );
  test('country results do not add a visited city', () async {
    final places = await search({
      'results': [
        {...city(1, 'A'), 'feature_code': 'PCLI'},
      ],
    });
    expect(places.single.cityKey, isNull);
    expect(places.single.countryCode, 'US');
  });
  test('empty response and malformed data are distinct', () async {
    expect(await search({'generationtime_ms': 1}), isEmpty);
    expect(await search({'results': []}), isEmpty);
    await expectLater(
      search({
        'results': [
          {...city(1, 'A'), 'latitude': 91},
        ],
      }),
      throwsFormatException,
    );
    await expectLater(
      geocode('test', client: MockClient((_) async => http.Response('', 503))),
      throwsA(isA<ApiException>()),
    );
  });
  testWidgets('validation, debounce and late completion', (t) async {
    final calls = <String>[];
    final old = Completer<List<DestinationInfo>>();
    final state = DestinationSearch(
      lookup: (q) async {
        calls.add(q);
        if (q == 'older') return old.future;
        return [];
      },
    );
    addTearDown(state.dispose);
    for (final input in [' ', '!', 'a', 'a' * 81]) {
      state.update(input, '전체');
      expect(state.validation, isNotNull);
      expect(state.loading, isFalse);
    }
    state.update('ol', '전체');
    await t.pump(const Duration(milliseconds: 300));
    state.update('older', '전체');
    await t.pump(const Duration(milliseconds: 400));
    expect(state.loading, isTrue);
    state.update('newer', '전체');
    await t.pump(const Duration(milliseconds: 400));
    expect(calls, ['older', 'newer']);
    expect(state.loading, isFalse);
    old.complete([resolveDestination('Tokyo')!]);
    await t.pump();
    expect(state.remote, isEmpty);
  });
  testWidgets('network error keeps local matches and allows retry', (t) async {
    t.view.physicalSize = const Size(550, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var attempts = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RecommendationsDialog(
            lookup: (q) async {
              if (++attempts == 1) throw http.ClientException('offline');
              return [];
            },
          ),
        ),
      ),
    );
    await t.enterText(
      find.byKey(const ValueKey('destination-search')),
      'Seoul',
    );
    await t.pump();
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('suggest-서울')), findsOneWidget);
    await t.tap(find.text('다시 시도'));
    await t.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('다시 시도'), findsNothing);
    expect(find.text('검색 결과 1개'), findsOneWidget);
  });

  testWidgets(
    'selecting a remote city opens the existing editor and adds a trip',
    (t) async {
      t.view.physicalSize = const Size(550, 1100);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          home: ListScreen(
            load: () async => [],
            lookup: (_) => search({
              'results': [city(1, 'A'), city(2, 'B')],
            }),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('open-recommendations')));
      await t.pumpAndSettle();
      await t.enterText(
        find.byKey(const ValueKey('destination-search')),
        'Springfield',
      );
      await t.pumpAndSettle();
      final button = find.byKey(const ValueKey('suggest-2'));
      await t.ensureVisible(button);
      await t.tap(button);
      await t.pumpAndSettle();
      expect(find.text('자동 인식 국가: 미국'), findsOneWidget);
      await t.tap(find.text('저장'));
      await t.pumpAndSettle();
      expect(find.text('Springfield 여행'), findsOneWidget);
    },
  );
}
