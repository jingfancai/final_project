import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:mid_project_template/api.dart';
import 'package:mid_project_template/destinations.dart';
import 'package:mid_project_template/interactive_map.dart';
import 'package:mid_project_template/models.dart';
import 'package:mid_project_template/place_info.dart';
import 'package:mid_project_template/trip_insights.dart';
import 'package:mid_project_template/visited_places_map.dart';
import 'package:mid_project_template/weather.dart';
import 'package:mid_project_template/weather_card.dart';

// No public tile or forecast requests during tests.
class _Tiles extends TileProvider {
  @override
  ImageProvider<Object> getImage(
    TileCoordinates coordinates,
    TileLayer options,
  ) => MemoryImage(TileProvider.transparentImage);
}

const point = (lat: 37.57, lon: 126.98);

Map<String, Object> forecast(int temperature) => {
  'timezone': 'Asia/Seoul',
  'current': {
    'time': '2026-12-18T14:15',
    'weather_code': 61,
    'temperature_2m': temperature,
    'apparent_temperature': 7.5,
    'relative_humidity_2m': 60,
    'wind_speed_10m': 5.3,
  },
  'daily': {
    'time': [for (var d = 18; d <= 25; d++) '2026-12-$d'],
    'temperature_2m_max': [12, 14, 9, 8, 9, 10, 8, 7],
    'temperature_2m_min': [-1, 4, 3, -2, 1, 2, 0, 1],
    'weather_code': [61, 3, 0, 71, 0, 1, 2, 3],
  },
};

http.Response response(int t) => http.Response(jsonEncode(forecast(t)), 200);

WeatherService service(Future<http.Response> Function(http.Request) handler) {
  final api = WeatherService(client: MockClient(handler));
  addTearDown(api.dispose);
  return api;
}

DestinationInfo place(int id, double lat, double lon) => DestinationInfo(
  'US',
  '미국',
  const ['Springfield', '스프링필드'],
  photoUrl: defaultTripPhoto,
  cityId: 'geonames-$id',
  geoId: id,
  latitude: lat,
  longitude: lon,
  region: 'Area $id',
);

class _FailedTile extends Fake implements TileImage {}

void main() {
  testWidgets(
    'upcoming and ongoing trips share weather but show seven and three days',
    (t) async {
      var calls = 0;
      final api = service((_) async {
        calls++;
        return response(10);
      });
      Widget screen(TripStatus status) => Provider<WeatherService>.value(
        value: api,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PlaceInfo(place: place(1, 38, -88), status: status),
            ),
          ),
        ),
      );
      await t.pumpWidget(screen(TripStatus.past));
      await t.pumpAndSettle();
      expect(find.byType(VisitedPlacesMap), findsOneWidget);
      expect(find.byType(WeatherCard), findsNothing);
      expect(calls, 0);
      await t.pumpWidget(screen(TripStatus.upcoming));
      await t.pumpAndSettle();
      expect(find.text('12/25'), findsOneWidget);
      await t.pumpWidget(screen(TripStatus.ongoing));
      await t.pumpAndSettle();
      expect(find.text('12/21'), findsOneWidget);
      expect(find.text('12/22'), findsNothing);
      expect(find.text('12/25'), findsNothing);
      expect(calls, 1);
    },
  );

  testWidgets('timeout is recoverable and never caches the failure', (t) async {
    var calls = 0;
    final stalled = Completer<http.Response>();
    final api = service((_) async {
      if (++calls == 1) return stalled.future;
      return response(11);
    });
    final timeout = expectLater(
      api.load(point),
      throwsA(isA<TimeoutException>()),
    );
    await t.pump(const Duration(seconds: 9));
    await timeout;
    stalled.complete(response(3));
    await t.pump();
    expect((await api.load(point))!.temperature, 11);
  });

  testWidgets(
    'tile error shows the bundled map and retry restores the same place',
    (t) async {
      await t.pumpWidget(
        Provider<TileFactory>.value(
          value: _Tiles.new,
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: VisitedPlacesMap.preview(place: place(1, 38, -91)),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final layer = t.widget<TileLayer>(find.byType(TileLayer));
      layer.errorTileCallback!(_FailedTile(), Exception('offline'), null);
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('visited-map-viewer')), findsOneWidget);
      await t.tap(find.text('지도 다시 시도'));
      await t.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('map-marker-US/geonames-1')),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    },
  );

  test(
    'current and seven days use local time, correct units and shared requests',
    () async {
      var calls = 0;
      final api = service((r) async {
        calls++;
        expect(r.method, 'GET');
        expect(r.url.host, 'api.open-meteo.com');
        expect(r.url.path, '/v1/forecast');
        final q = r.url.queryParameters;
        expect(q['latitude'], '37.57');
        expect(q['longitude'], '126.98');
        expect(q['timezone'], 'auto');
        expect(q['forecast_days'], '8');
        expect(q['wind_speed_unit'], 'kmh');
        expect(q['current'], contains('apparent_temperature'));
        return response(10);
      });
      final first = api.load(point);
      expect(api.load(point), same(first));
      final data = (await first)!;
      expect(data.time, '2026-12-18T14:15');
      expect(data.zone, 'Asia/Seoul');
      expect(data.days, hasLength(8));
      expect(data.days.first.low, -1);
      expect(data.days.first.high, 12);
      expect(data.apparent, 7.5);
      expect(data.humidity, 60);
      expect(data.wind, 5.3);
      expect(await api.load(point), same(data));
      expect(calls, 1);
      await api.load(point, refresh: true);
      expect(calls, 2);
    },
  );
  test(
    'errors are not cached and invalid coordinates never leave the app',
    () async {
      var calls = 0;
      final api = service((_) async {
        calls++;
        if (calls == 1) throw http.ClientException('offline');
        if (calls == 2) return http.Response('', 503);
        if (calls == 3) return http.Response('not json', 200);
        return response(10);
      });
      await expectLater(
        api.load((lat: 91.0, lon: 0.0)),
        throwsA(isA<ApiException>()),
      );
      expect(calls, 0);
      await expectLater(api.load(point), throwsA(isA<http.ClientException>()));
      await expectLater(api.load(point), throwsA(isA<ApiException>()));
      await expectLater(api.load(point), throwsFormatException);
      expect((await api.load(point))!.temperature, 10);
    },
  );
  test('empty current, broken arrays and API errors are distinct', () {
    expect(Weather.parse({'current': null}), isNull);
    expect(() => Weather.parse({'error': true}), throwsFormatException);
    expect(
      () => Weather.parse({
        ...forecast(5),
        'daily': {'time': []},
      }),
      throwsFormatException,
    );
  });
  test('WMO weather codes produce Korean labels and icons', () {
    expect(weatherCondition(0).label, '맑음');
    expect(weatherCondition(45).label, '안개');
    expect(weatherCondition(61).icon, Icons.water_drop_outlined);
    expect(weatherCondition(75).label, '눈');
    expect(weatherCondition(95).label, '뇌우');
    expect(weatherCondition(999).label, '날씨 정보 미분류');
  });

  test(
    'same-name places keep separate markers, duplicate trips are grouped',
    () {
      Item trip(int id, DestinationInfo location) => Item(
        id: id,
        title: 'Trip $id',
        subtitle: '',
        image: '',
        selectedPlace: location,
        destination: location.cityName,
        startDate: '2021-01-01',
        endDate: '2021-01-04',
      );
      final a = place(1, 38, -91);
      final b = place(2, 40, -89);
      final cities = visitedCities([
        trip(1, a),
        trip(2, b),
        trip(3, a),
        trip(4, b).copyWith(deleted: true),
      ], DateTime(2026));
      expect(cities, hasLength(2));
      final first = cities.singleWhere((c) => c.destination.geoId == 1);
      expect(first.trips.map((t) => t.id), [1, 3]);
      expect(markerPoint(first).latitude, 38);
      expect(markerPoint(first).longitude, -91);
    },
  );

  testWidgets('weather retry recovers from HTTP failure and empty result', (
    t,
  ) async {
    var attempts = 0;
    final api = service(
      (_) async => switch (++attempts) {
        1 => http.Response('', 500),
        2 => http.Response('{"current":null}', 200),
        _ => response(10),
      },
    );
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WeatherCard(point: point, service: api),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('날씨를 불러오지 못했어요.'), findsOneWidget);
    await t.tap(find.text('날씨 다시 시도'));
    await t.pumpAndSettle();
    expect(find.text('현재 날씨 정보가 없어요.'), findsOneWidget);
    await t.tap(find.text('날씨 다시 시도'));
    await t.pumpAndSettle();
    expect(find.text('10.0°C'), findsOneWidget);
    expect(find.textContaining('Asia/Seoul'), findsOneWidget);
  });

  testWidgets(
    '320dp: switching cities updates map and weather, ignores stale reply',
    (t) async {
      t.view.physicalSize = const Size(320, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final pending = Completer<http.Response>();
      final requests = <Uri>[];
      final api = service((request) async {
        requests.add(request.url);
        if (requests.length == 1) return pending.future;
        return response(11);
      });
      Widget screen(DestinationInfo p) => MultiProvider(
        providers: [
          Provider<TileFactory>.value(value: _Tiles.new),
          Provider<WeatherService>.value(value: api),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: PlaceInfo(place: p)),
          ),
        ),
      );
      await t.pumpWidget(screen(place(1, 38, -91)));
      await t.pump();
      expect(find.text('현지 날씨를 불러오는 중…'), findsOneWidget);
      await t.pumpWidget(screen(place(2, 40, -89)));
      await t.pumpAndSettle();
      final marker = t
          .widget<MarkerLayer>(find.byType(MarkerLayer))
          .markers
          .single;
      expect(marker.point.latitude, 40);
      expect(marker.point.longitude, -89);
      expect(
        requests.last.queryParameters['latitude'],
        marker.point.latitude.toString(),
      );
      expect(
        requests.last.queryParameters['longitude'],
        marker.point.longitude.toString(),
      );
      expect(
        t.widget<FlutterMap>(find.byType(FlutterMap)).options.initialCenter,
        marker.point,
      );
      expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
      pending.complete(response(4));
      await t.pumpAndSettle();
      expect(find.text('11.0°C'), findsOneWidget);
      expect(find.text('4.0°C'), findsNothing);
      expect(requests, hasLength(2));
      await t.tap(find.byTooltip('기본 지도 보기'));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('visited-map-viewer')), findsOneWidget);
      expect(find.text('11.0°C'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('recap fits cities and opens only the tapped city trips', (
    t,
  ) async {
    final trips = [
      for (final name in ['Tokyo', 'Osaka'])
        Item(
          id: name == 'Tokyo' ? 1 : 2,
          title: name,
          subtitle: '',
          image: '',
          destination: name,
          startDate: '2020-01-01',
          endDate: '2020-01-02',
        ),
    ];
    await t.pumpWidget(
      Provider<TileFactory>.value(
        value: _Tiles.new,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              key: const PageStorageKey('footprints'),
              child: Builder(
                builder: (context) {
                  // Simulate a saved scroll offset before the city tile mounts.
                  PageStorage.of(context).writeState(context, 292.0);
                  return VisitedPlacesMap(items: trips);
                },
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('도시별 여행 보기'), findsNothing);
    final crs = t.widget<FlutterMap>(find.byType(FlutterMap)).options.crs;
    expect(crs.wrapLng, isNull);
    expect(crs.replicatesWorldLongitude, isFalse);
    expect(
      t.widget<FlutterMap>(find.byType(FlutterMap)).options.initialCameraFit,
      isNotNull,
    );
    expect(
      t.widget<MarkerLayer>(find.byType(MarkerLayer)).markers,
      hasLength(2),
    );
    await t.tap(find.byKey(const ValueKey('map-marker-JP/tokyo')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('map-trip-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('map-trip-2')), findsNothing);
  });
}
