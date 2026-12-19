import 'dart:convert';
import 'dart:io';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:mid_project_template/api.dart';
import 'package:mid_project_template/continents.dart';
import 'package:mid_project_template/destinations.dart';
import 'package:mid_project_template/models.dart';
import 'package:mid_project_template/screens/c_result_sheet.dart';
import 'package:mid_project_template/trip_record.dart';
import 'package:mid_project_template/trip_statistics.dart';
import 'package:mid_project_template/trip_store.dart';
import 'package:mid_project_template/visited_places_map.dart';

final today = DateTime(2027, 1, 1);
Item trip(
  int id,
  String destination, {
  String start = '2025-12-31',
  String? end,
}) => Item(
  id: id,
  title: 'Trip $id',
  destination: destination,
  image: '',
  subtitle: '',
  startDate: start,
  endDate: end ?? start,
);

DestinationInfo city(String code, {bool point = true}) => DestinationInfo(
  code,
  code,
  const ['Springfield', '스프링필드'],
  photoUrl: defaultTripPhoto,
  cityId: 'same',
  latitude: point ? 35 : null,
  longitude: point ? 50 : null,
);

void main() {
  test(
    'Rome counts from departure, caps days at today and keeps its departure year',
    () {
      final rome = trip(1, 'Rome', start: '2026-12-31', end: '2027-01-06');
      final history = TripHistory([rome], today);
      final stats = history.forYear(2026);
      expect(history.completed, 0);
      expect(history.ongoing, 1);
      expect(history.annual, {2026: 1});
      expect(stats.days, 2);
      expect(stats.ranking.single.code, 'IT');
      expect(stats.percent('유럽'), 100);
      expect(stats.markers.single.destination.cityKey, 'IT/rome');
      expect(history.forYear(2027).trips, isEmpty);
      expect(
        TripHistory([rome], DateTime(2026, 12, 30)).forYear().trips,
        isEmpty,
      );
      final ended = TripHistory([rome], DateTime(2027, 1, 7));
      expect(ended.completed, 1);
      expect(ended.forYear().days, 7);
    },
  );

  testWidgets('single year bar reports a tap and empty trips show no charts', (
    t,
  ) async {
    Widget screen(List<Item> rows) => MaterialApp(
      home: Scaffold(
        body: ResultSheet(items: rows, onSelect: (_) {}),
      ),
    );
    await t.pumpWidget(screen([]));
    await t.pumpAndSettle();
    expect(find.byType(BarChart), findsNothing);
    expect(find.byType(PieChart), findsNothing);
    await t.pumpWidget(screen([trip(1, 'Tokyo', start: '2001-05-06')]));
    await t.pumpAndSettle();
    final bar = find.byType(BarChart);
    await t.ensureVisible(bar);
    await t.pumpAndSettle();
    final box = t.getRect(bar);
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    final target = Offset(box.center.dx + 17, box.bottom - 45);
    await mouse.moveTo(target);
    await t.pumpAndSettle();
    expect(find.text('2001년 · 1회'), findsOneWidget);
    await mouse.moveTo(Offset.zero);
    await t.pumpAndSettle();
    expect(find.text('2001년 · 1회'), findsNothing);
    await t.tapAt(target);
    await t.pumpAndSettle();
    expect(find.text('2001년 · 1회'), findsOneWidget);
    final ring = find.byType(PieChart);
    await t.ensureVisible(ring);
    await t.pumpAndSettle();
    await mouse.moveTo(t.getCenter(ring) + const Offset(67, 0));
    await t.pumpAndSettle();
    expect(find.text('아시아 · 1개 도시'), findsOneWidget);
    expect(find.text('일본 · 도쿄'), findsOneWidget);
    await mouse.removePointer();
  });

  test(
    'departure year, inclusive dates, overlaps, deleted and future trips',
    () {
      final history = TripHistory([
        trip(1, 'Tokyo', start: '2026-01-01'),
        trip(2, '도쿄', end: '2026-01-02'),
        trip(3, 'Paris', start: '2027-01-01'),
        trip(4, 'Osaka', start: '2027-01-02'),
        trip(5, 'Paris').copyWith(deleted: true),
        trip(6, 'London', start: '2025-02-30'),
        trip(7, 'Paris', start: ''),
        trip(8, 'Rome', end: '2025-01-01'),
        const Item(
          id: 9,
          title: 'Legacy',
          subtitle: '2024.02.28 – 03.01 · Tokyo',
          image: '',
        ),
      ], today);
      expect(history.annual.keys, [2024, 2025, 2026, 2027]);
      expect(history.annual.values, [1, 1, 1, 1]);
      expect(history.ongoing, 1);
      expect(history.upcoming, 1);
      expect(history.unknown, 3);
      final stats = history.forYear();
      expect(stats.days, 8);
      expect(stats.trips, hasLength(4));
      expect(stats.cityCount, 2);
      expect(stats.ranking.first.visits, 3);
      expect(history.forYear(2025).days, 3);
      expect(history.forYear(2026).markers.single.trips.single.id, 1);
      expect(history.forYear(2027).trips.single.id, 3);
    },
  );
  test(
    'multiple stops survive storage, one trip per country, competition ranks',
    () {
      final original = trip(1, 'Tokyo').copyWith(
        stops: [
          resolveDestination('Osaka')!,
          resolveDestination('Tokyo')!,
          resolveDestination('Paris')!,
        ],
      );
      final saved = TripRecord.decode(
        jsonDecode(jsonEncode(TripRecord(original).encode())),
      ).item;
      final stats = TripHistory([
        saved,
        trip(2, 'Tokyo'),
        trip(3, 'Paris'),
        trip(4, 'London'),
      ], today).forYear();
      expect(stats.trips, hasLength(4));
      expect(stats.ranking.map((r) => r.rank), [1, 1, 3]);
      expect(stats.ranking.map((r) => r.visits), [2, 2, 1]);
      expect(stats.markers, hasLength(4));
      expect(
        stats.markers.singleWhere((m) => m.destination.cityId == 'tokyo').trips,
        hasLength(2),
      );
      expect(stats.percent('아시아'), 50);
      expect(stats.percent('유럽'), 50);
    },
  );
  test(
    'same local ID across countries, missing locations and unclassified cities',
    () {
      final stats = TripHistory([
        trip(1, '').copyWith(selectedPlace: city('US', point: false)),
        trip(2, '').copyWith(selectedPlace: city('CA')),
        trip(3, '').copyWith(selectedPlace: city('ZZ', point: false)),
        trip(4, '').copyWith(countryCode: 'KR'),
      ], today).forYear();
      expect(stats.cityCount, 3);
      expect(stats.markers, hasLength(1));
      expect(stats.ranking, hasLength(3));
      expect(stats.percent('북아메리카'), closeTo(200 / 3, 0.001));
      expect(stats.distribution['미분류'], 1);
      expect(TripHistory([], today).forYear().percent('미분류'), 0);
      for (final code in ['KR', 'FR', 'CA', 'BR', 'EG', 'AU'].indexed) {
        expect(countriesByCode[code.$2]!.continent, continents[code.$1]);
      }
    },
  );
  test('json-server fixture reproduces the four original trips', () async {
    final data =
        jsonDecode(await File('mock_server/db.json').readAsString()) as Map;
    final rows = (data['items'] as List).map((r) => TripRecord.decode(r).item);
    final stats = TripHistory(rows, today).forYear(2026);
    expect(stats.trips, hasLength(4));
    expect(stats.days, 13);
    expect(stats.cityCount, 2);
    expect(stats.ranking.map((c) => c.visits), [3, 1]);
    expect(stats.markers, hasLength(2));
  });
  test('malformed row does not hide valid server data', () async {
    final state = TripStore(
      TripApi(
        client: MockClient(
          (_) async => http.Response.bytes(
            utf8.encode(jsonEncode([{}, trip(1, 'Tokyo').toJson()])),
            200,
          ),
        ),
      ),
    );
    addTearDown(state.dispose);
    await state.reload();
    expect(state.skippedRecords, 1);
    expect(state.history.forYear().cityCount, 1);
  });
  testWidgets(
    'Provider refresh, filter, edits, status and deletion update the map at 320 dp',
    (t) async {
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final state = TripStore.preview(
        () async => [
          trip(1, 'Tokyo', start: '2001-01-01'),
          trip(2, 'Paris', start: '2002-01-01'),
        ],
      );
      addTearDown(state.dispose);
      await state.reload();
      await t.pumpWidget(
        ChangeNotifierProvider.value(
          value: state,
          child: MaterialApp(
            home: Scaffold(
              body: ResultSheet(items: const [], onSelect: (_) {}),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      List<String?> markers() => t
          .widget<VisitedPlacesMap>(find.byType(VisitedPlacesMap))
          .markers!
          .map((m) => m.destination.cityKey)
          .toList();
      expect(markers(), hasLength(2));
      expect(find.byType(BarChart), findsOneWidget);
      expect(find.byType(PieChart), findsOneWidget);
      final filter = find.byKey(const ValueKey('stats-year-2001'));
      await t.ensureVisible(filter);
      await t.pumpAndSettle();
      await t.tap(filter);
      await t.pumpAndSettle();
      expect(markers(), ['JP/tokyo']);
      await state.save(trip(1, 'Osaka', start: '2001-01-01'));
      await t.pumpAndSettle();
      expect(markers(), ['JP/osaka']);
      final added = await state.save(
        trip(0, 'Tokyo', start: '2001-02-01'),
        create: true,
      );
      await t.pumpAndSettle();
      expect(markers(), hasLength(2));
      await state.save(added.copyWith(deleted: true));
      await t.pumpAndSettle();
      expect(markers(), ['JP/osaka']);
      await state.save(trip(1, 'Osaka', start: '2100-01-01'));
      await t.pumpAndSettle();
      expect(markers(), ['FR/paris']);
      final all = find.byKey(const ValueKey('stats-year-null'));
      expect(t.widget<ChoiceChip>(all).selected, isTrue);
      await state.reload();
      await t.pumpAndSettle();
      expect(t.widget<ChoiceChip>(all).selected, isTrue);
      expect(markers(), hasLength(2));
      expect(t.takeException(), isNull);
    },
  );
}
