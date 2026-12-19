// Host-only integration test. Run with flutter test tool/server_integration_test.dart.
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:mid_project_template/api.dart';
import 'package:mid_project_template/destinations.dart';
import 'package:mid_project_template/models.dart';
import 'package:mid_project_template/trip_store.dart';

class _LoopbackHttp extends HttpOverrides {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'isolated server and fresh store agree on cities, dates and deletion',
    () async {
      await loadDestinations();
      return HttpOverrides.runWithHttpOverrides(() async {
        final dir = await Directory.systemTemp.createTemp('booklet-sync-');
        addTearDown(() async {
          await dir.delete(recursive: true);
        });
        final file = File('${dir.path}/db.json');
        await file.writeAsString('{"items":[]}');
        final server = await Process.start('node', [
          '-e',
          "const s=require('./mock_server/server')(process.argv[1]).listen(0,'127.0.0.1',()=>console.log(s.address().port))",
          file.path,
        ]);
        addTearDown(() async {
          server.kill();
          await server.exitCode;
        });
        final port = int.parse(
          String.fromCharCodes(
            await server.stdout.first.timeout(const Duration(seconds: 10)),
          ).trim(),
        );
        TripStore fresh() {
          final store = TripStore(TripApi(base: 'http://127.0.0.1:$port/'));
          addTearDown(store.dispose);
          return store;
        }

        final first = fresh();
        await first.reload();
        expect(first.loadError, isNull);
        expect(first.items, isEmpty);
        const trip = Item(
          id: 81,
          title: '여행',
          subtitle: '',
          image: '',
          destination: 'Seoul',
          startDate: '2024-02-28',
          endDate: '2024-03-01',
        );
        final saved = await first.save(trip, create: true);
        expect(first.history.forYear(2024).days, 3);
        expect(
          first.history.forYear().markers.single.destination.countryCode,
          'KR',
        );
        await first.save(
          saved.copyWith(
            destination: 'Tokyo',
            favorite: true,
            startDate: '2025-01-01',
            endDate: '2025-01-01',
          ),
        );
        expect(first.history.forYear(2024).trips, isEmpty);
        final second = fresh();
        await second.reload();
        expect(second.items.single.favorite, isTrue);
        final stats = second.history.forYear(2025);
        expect(stats.days, 1);
        expect(stats.ranking.single.code, 'JP');
        expect(stats.markers.single.destination.countryCode, 'JP');
        await second.save(second.items.single.copyWith(deleted: true));
        await first.reload();
        expect(first.loadError, isNull);
        expect(first.items, isEmpty);
        expect(first.history.forYear().markers, isEmpty);
        expect(first.history.annual, isEmpty);
      }, _LoopbackHttp());
    },
  );
}
