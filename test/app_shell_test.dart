import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mid_project_template/design.dart';
import 'package:mid_project_template/main.dart';
import 'package:mid_project_template/models.dart';
import 'package:mid_project_template/trip_store.dart';
import 'package:mid_project_template/trip_statistics.dart';
import 'package:mid_project_template/visited_places_map.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('appearance defaults to system and restores each preference', () async {
    final initial = Appearance();
    await initial.restore();
    expect(initial.mode, ThemeMode.system);
    for (final mode in [ThemeMode.dark, ThemeMode.light, ThemeMode.system]) {
      expect(await initial.choose(mode), isTrue);
      final restored = Appearance();
      await restored.restore();
      expect(restored.mode, mode);
      restored.dispose();
    }
    initial.dispose();
  });

  test('footprints include ongoing cities once and exclude future visits', () {
    const trip = Item(
      id: 1,
      title: '서울',
      destination: 'Seoul',
      subtitle: '',
      image: '',
      startDate: '2024-12-31',
      endDate: '2025-01-01',
    );
    final history = TripHistory([
      trip,
      trip.copyWith(id: 2, startDate: '2025-02-01', endDate: '2025-02-01'),
      trip.copyWith(
        id: 3,
        destination: 'Tokyo',
        startDate: '2025-03-01',
        endDate: '2025-03-02',
      ),
      trip.copyWith(id: 4, startDate: '2026-03-01', endDate: '2026-03-02'),
      trip.copyWith(id: 5, deleted: true),
    ], DateTime(2025, 3, 2));
    expect(history.forYear().trips, hasLength(3));
    final all = history.forYear();
    expect(all.ranking, hasLength(2));
    expect(all.cityCount, 2);
    expect(
      all.markers
          .where((city) => city.ongoingAt(history.day))
          .single
          .destination
          .countryCode,
      'JP',
    );
    expect(history.forYear(2024).trips.single.id, 1);
    expect(history.forYear(2025).trips, hasLength(2));
    expect(history.forYear(2026).trips, isEmpty);
    final repeat = TripHistory([
      trip,
      trip.copyWith(id: 6, startDate: '2025-03-01', endDate: '2025-03-02'),
    ], history.day);
    expect(repeat.forYear().ranking.single.visits, 2);
    expect(repeat.forYear().markers.single.ongoingAt(history.day), isTrue);
    expect(repeat.forYear(2024).markers.single.ongoingAt(history.day), isFalse);
    expect(
      repeat.forYear().markers.single.ongoingAt(DateTime(2025, 3, 3)),
      isFalse,
    );
  });

  testWidgets(
    'four tabs share records, retain queries and respect a bottom inset',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 740);
      t.view.padding = const FakeViewPadding(bottom: 34);
      addTearDown(t.view.reset);
      var loads = 0;
      final store = TripStore.preview(() async {
        loads++;
        return <Item>[];
      });
      await store.reload();
      final appearance = Appearance();
      await t.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: store),
            ChangeNotifierProvider.value(value: appearance),
          ],
          child: const MidProjectApp(),
        ),
      );
      await t.pumpAndSettle();
      Finder tab(int i) => find.byKey(ValueKey('tab-$i'));
      Future<void> open(int i) async {
        await t.tap(tab(i));
        await t.pumpAndSettle();
      }

      expect(t.getBottomLeft(tab(0)).dy, lessThanOrEqualTo(706));
      expect(find.byType(FloatingActionButton), findsOneWidget);
      await t.tap(find.byTooltip('화면 설정'));
      await t.pumpAndSettle();
      await t.tap(find.text('다크 모드'));
      await t.pumpAndSettle();
      expect(
        t.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await open(1);
      final location = find.byKey(const ValueKey('destination-search'));
      await t.enterText(location, '한');
      await t.pumpAndSettle();
      await open(0);
      await t.ensureVisible(find.byType(FilterChip));
      await t.pumpAndSettle();
      await t.tap(find.byType(FilterChip));
      await t.pumpAndSettle();
      final query = find.byKey(const ValueKey('trip-search'));
      await t.enterText(query, '서울');
      await t.pumpAndSettle();
      await open(3);
      expect(find.text('나의 여행 통계'), findsOneWidget);
      await open(1);
      expect(t.widget<TextField>(location).controller!.text, '한');
      await open(0);
      expect(t.widget<TextField>(query).controller!.text, '서울');
      expect(t.widget<FilterChip>(find.byType(FilterChip)).selected, isTrue);
      await t.tap(find.byType(FilterChip));
      await t.pumpAndSettle();
      const item = Item(
        id: 1,
        title: '서울 산책',
        subtitle: '서울',
        image: '',
        destination: 'Seoul',
        startDate: '2001-01-01',
        endDate: '2001-01-02',
      );
      final saved = await store.save(item, create: true);
      await t.pumpAndSettle();
      expect(find.text('서울 산책'), findsOneWidget);
      await open(2);
      expect(find.text('나의 발자취'), findsOneWidget);
      expect(find.text('방문 국가 1개 · 도시 1개'), findsOneWidget);
      expect(find.byType(VisitedPlacesMap), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('footprint-year-2001')));
      await t.pumpAndSettle();
      await open(3);
      expect(find.byType(VisitedPlacesMap), findsNothing);
      await open(2);
      expect(
        t
            .widget<ChoiceChip>(
              find.byKey(const ValueKey('footprint-year-2001')),
            )
            .selected,
        isTrue,
      );
      await store.save(
        saved.copyWith(startDate: '2002-01-01', endDate: '2002-01-03'),
      );
      await t.pumpAndSettle();
      expect(find.text('2002년'), findsOneWidget);
      expect(find.text('2001년'), findsNothing);
      await store.save(saved.copyWith(deleted: true));
      await t.pumpAndSettle();
      expect(find.byType(VisitedPlacesMap), findsNothing);
      expect(find.text('여행을 시작하면 이곳에 발자취가 남아요.'), findsOneWidget);
      await open(0);
      expect(find.text('서울 산책'), findsNothing);
      expect(loads, 1);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
      store.dispose();
      appearance.dispose();
    },
  );
}
