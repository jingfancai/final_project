import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mid_project_template/api.dart';
import 'package:mid_project_template/models.dart';
import 'package:mid_project_template/destinations.dart';
import 'package:mid_project_template/trip_editor.dart';
import 'package:mid_project_template/trip_insights.dart';
import 'package:mid_project_template/trip_plans.dart';
import 'package:mid_project_template/trip_store.dart';
import 'package:provider/provider.dart';

const trip = Item(
  id: 81,
  title: '여행',
  subtitle: '',
  image: '',
  destination: 'Springfield',
  startDate: '2026-01-01',
  endDate: '2026-01-10',
  selectedPlace: DestinationInfo(
    'US',
    '미국',
    ['Springfield', '스프링필드'],
    region: 'IL',
    geoId: 123,
    cityId: 'geonames-123',
    latitude: 39.8,
    longitude: -89.6,
    photoUrl: 'https://example.org/test.jpg',
  ),
);

TripStore store(Future<http.Response> Function(http.Request) handler) {
  final state = TripStore(TripApi(client: MockClient(handler)));
  addTearDown(state.dispose);
  return state;
}

void main() {
  test(
    'POST PUT reload DELETE and undo preserve photos, notes, plans and city',
    () async {
      Map<String, dynamic>? row;
      final methods = <String>[];
      Future<http.Response> server(http.Request req) async {
        methods.add(req.method);
        if (req.method == 'GET') {
          return http.Response.bytes(utf8.encode(jsonEncode([?row])), 200);
        }
        if (req.method == 'DELETE') {
          expect(req.url.queryParameters['revision'], '1');
          row = null;
          return http.Response('{}', 200);
        }
        row = jsonDecode(utf8.decode(req.bodyBytes)) as Map<String, dynamic>;
        row!['revision'] = req.method == 'POST' ? 0 : 1;
        return http.Response.bytes(
          utf8.encode(jsonEncode(row)),
          req.method == 'POST' ? 201 : 200,
        );
      }

      final first = store(server);
      await first.save(trip, create: true);
      final bytes = Uint8List.fromList([1, 2, 3]);
      await first.save(
        trip.copyWith(favorite: true, photos: List.filled(10, bytes)),
        notes: [
          Note(id: 1, itemId: 81, text: '메모', date: '2026-01-02', photo: bytes),
        ],
        plans: const [
          TravelPlan(
            date: '2026-01-02',
            time: '12:30',
            place: '역',
            activity: '출발',
            completed: true,
          ),
        ],
      );
      final second = store(server);
      await second.reload();
      expect(second.loadError, isNull);
      final r = second.record(81);
      expect(r.item.favorite, isTrue);
      expect(r.item.photos, hasLength(10));
      expect(r.item.photos, everyElement(equals(bytes)));
      expect(r.notes.single.photo, bytes);
      expect(r.plans.single.completed, isTrue);
      final today = DateTime(2026, 1, 4);
      expect(visitedCities(second.items, today).single.destination.geoId, 123);
      expect(TripSummary(second.items, {81}, today).visitedCities, 1);
      await second.save(r.item.copyWith(deleted: true));
      expect(visitedCities(second.items, today), isEmpty);
      expect(TripSummary(second.items, {}, today).total, 0);
      await second.save(r.item, create: true, restore: r);
      expect(second.record(81).notes.single.text, '메모');
      expect(methods, ['POST', 'PUT', 'GET', 'DELETE', 'POST']);
    },
  );

  test('failed refresh and writes keep the last confirmed list', () async {
    var initial = true;
    final state = store((req) async {
      if (!initial) {
        return http.Response('bad', req.method == 'GET' ? 200 : 500);
      }
      initial = false;
      return http.Response.bytes(utf8.encode(jsonEncode([trip.toJson()])), 200);
    });
    await state.reload();
    await state.reload();
    expect(state.loadError, isA<ApiException>());
    for (final changed in [
      trip.copyWith(deleted: true),
      trip.copyWith(favorite: true),
    ]) {
      await expectLater(state.save(changed), throwsA(isA<ApiException>()));
      expect(state.items.single.favorite, isFalse);
      expect(state.saving, isFalse);
    }
  });

  testWidgets(
    'provider rejects duplicate POST and releases busy state after timeout',
    (t) async {
      final pending = Completer<http.Response>();
      var calls = 0;
      final state = store((_) {
        calls++;
        return pending.future;
      });
      await t.pumpWidget(
        ChangeNotifierProvider.value(
          value: state,
          child: Builder(
            builder: (context) => Text(
              context.watch<TripStore>().saving ? 'busy' : 'ready',
              textDirection: TextDirection.ltr,
            ),
          ),
        ),
      );
      final request = expectLater(
        state.save(trip, create: true),
        throwsA(isA<ApiException>()),
      );
      await t.pump();
      expect(find.text('busy'), findsOneWidget);
      await expectLater(
        state.save(trip, create: true),
        throwsA(isA<ApiException>()),
      );
      await t.pump(const Duration(seconds: 21));
      await request;
      await t.pump();
      expect(find.text('ready'), findsOneWidget);
      expect(calls, 1);
      expect(state.items, isEmpty);
      pending.complete(http.Response('{}', 201));
      await t.pump();
      expect(state.items, isEmpty);
    },
  );

  testWidgets(
    'form rejects blank title, unrecognized place and inverted range',
    (t) async {
      var calls = 0;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TripEditor(
              save: (item) async {
                calls++;
                return item;
              },
            ),
          ),
        ),
      );
      Future<void> fill(String key, String text) async {
        await t.enterText(find.byKey(ValueKey(key)), text);
      }

      await fill('trip-title', '   ');
      await fill('trip-destination', 'zz-unknown-zz');
      await fill('trip-start', '2026-05-03');
      await fill('trip-end', '2026-05-02');
      await t.tap(find.text('저장'));
      await t.pumpAndSettle();
      expect(find.text('필수 항목입니다.'), findsOneWidget);
      expect(find.text('세계 여행지 검색에서 목적지를 선택해 주세요.'), findsOneWidget);
      expect(find.text('종료일은 출발일보다 빠를 수 없어요.'), findsOneWidget);
      expect(calls, 0);
    },
  );
}
