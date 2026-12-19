import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mid_project_template/api.dart';
import 'package:mid_project_template/app_shell.dart';
import 'package:mid_project_template/design.dart';
import 'package:mid_project_template/trip_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'calendar rollover refreshes shared snapshots without another GET',
    () async {
      var loads = 0;
      final store = TripStore.preview(() async {
        loads++;
        return [];
      });
      addTearDown(store.dispose);
      await store.reload();
      final old = store.history;
      var events = 0;
      store.addListener(() => events++);
      store.refreshCalendar();
      expect(store.history, isNot(same(old)));
      expect(events, 1);
      expect(loads, 1);
    },
  );

  testWidgets('timeout ends loading and retry ignores the late response', (
    t,
  ) async {
    final lateResponse = Completer<http.Response>();
    var calls = 0;
    final store = TripStore(
      TripApi(
        client: MockClient((_) async {
          if (++calls == 1) return lateResponse.future;
          return http.Response('[]', 200);
        }),
      ),
    );
    addTearDown(store.dispose);
    final request = store.reload();
    await store.reload();
    await t.pump();
    await t.pump(const Duration(seconds: 11));
    await request;
    expect(store.loading, isFalse);
    expect(store.loadError, isA<ApiException>());
    await store.reload();
    lateResponse.complete(http.Response('bad', 500));
    await t.pump();
    expect(calls, 2);
    expect(store.loadError, isNull);
    expect(store.items, isEmpty);
  });

  test('rapid theme changes persist only the final selection', () async {
    SharedPreferences.setMockInitialValues({});
    final appearance = Appearance();
    final restored = Appearance();
    addTearDown(appearance.dispose);
    addTearDown(restored.dispose);
    await Future.wait(
      [
        ThemeMode.dark,
        ThemeMode.system,
        ThemeMode.light,
      ].map(appearance.choose),
    );
    await restored.restore();
    expect(restored.mode, ThemeMode.light);
  });

  testWidgets('rapid tab changes and keyboard keep the active page', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 640);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: Booklet.theme(Brightness.dark),
        home: AppShell(
          pages: [
            for (final label in ['A', 'B', 'C', 'D'])
              (_) => Center(child: Text(label)),
          ],
        ),
      ),
    );
    for (final i in [1, 2, 3, 0, 2]) {
      await t.tap(find.byKey(ValueKey('tab-$i')));
      await t.pump(const Duration(milliseconds: 30));
    }
    t.view.viewInsets = const FakeViewPadding(bottom: 260);
    await t.pumpAndSettle();
    expect(find.text('C'), findsOneWidget);
    expect(find.byKey(const ValueKey('tab-2')), findsNothing);
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('tab-2')), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
