// Travel Booklet v2
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'api.dart';
import 'design.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'trip_store.dart';
import 'interactive_map.dart';
import 'screens/a_list_screen.dart';
import 'destinations.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final appearance = Appearance();
  await Future.wait([loadDestinations(), appearance.restore()]);
  LicenseRegistry.addLicense(() async* {
    for (final family in ['Inter', 'Pretendard']) {
      yield LicenseEntryWithLineBreaks([
        family,
      ], await rootBundle.loadString('assets/fonts/$family-LICENSE.txt'));
    }
  });
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: appearance),
        ChangeNotifierProvider(create: (_) => TripStore(TripApi())..reload()),
        Provider<TileFactory>.value(value: osmTiles),
        Provider<WeatherService>(
          create: (_) => WeatherService(),
          dispose: (_, service) => service.dispose(),
        ),
      ],
      child: const MidProjectApp(),
    ),
  );
}

class MidProjectApp extends StatelessWidget {
  const MidProjectApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      locale: const Locale("ko", "KR"),
      supportedLocales: const [Locale("ko", "KR")],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      title: 'Travel Booklet v2',
      debugShowCheckedModeBanner: false,
      theme: Booklet.theme(Brightness.light),
      darkTheme: Booklet.theme(Brightness.dark),
      themeMode: context.watch<Appearance>().mode,
      themeAnimationDuration: Booklet.motion,
      home: const ListScreen(withNavigation: true),
    );
  }
}
