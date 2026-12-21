import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'choice_example.dart';

class Appearance extends ChangeNotifier {
  static const key = 'appearance.mode';
  ThemeMode mode = ThemeMode.system;
  Future<void> _writes = Future.value();

  Future<void> restore() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getString(key);
      mode =
          ThemeMode.values.where((m) => m.name == saved).firstOrNull ??
          ThemeMode.system;
    } catch (_) {
      mode = ThemeMode.system;
    }
    notifyListeners();
  }

  Future<bool> choose(ThemeMode next) {
    mode = next;
    notifyListeners();
    final result = _writes.then((_) async {
      try {
        return await (await SharedPreferences.getInstance()).setString(
          key,
          next.name,
        );
      } catch (_) {
        return false;
      }
    });
    _writes = result.then<void>((_) {});
    return result;
  }
}

abstract final class Booklet {
  static const gutter = 20.0;
  static const radius = 20.0;
  static const motion = Duration(milliseconds: 240);
  static ThemeData theme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final brand = Color(dark ? 0xFF58B8A5 : 0xFF176B60);
    final paper = dark ? Colors.black : Colors.white;
    final card = Color(dark ? 0xFF1C1C1E : 0xFFF6F7F8);
    final ink = Color(dark ? 0xFFF5F5F7 : 0xFF111111);
    final line = Color(dark ? 0xFF38383A : 0xFFE8EAED);
    final scheme =
        ColorScheme.fromSeed(seedColor: brand, brightness: brightness).copyWith(
          primary: brand,
          onPrimary: paper,
          surface: paper,
          onSurface: ink,
          surfaceContainer: card,
          surfaceContainerLow: card,
          surfaceContainerHighest: dark ? const Color(0xFF2C2C2E) : card,
          onSurfaceVariant: Color(dark ? 0xFFA1A1AA : 0xFF73777F),
          outlineVariant: line,
          secondary: brand,
          secondaryContainer: Color.alphaBlend(
            brand.withValues(alpha: .14),
            card,
          ),
          onSecondaryContainer: brand,
        );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
    );
    final field = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide.none,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: paper,
      dividerColor: line,
      iconTheme: IconThemeData(color: ink, size: 22),
      datePickerTheme: DatePickerThemeData(
        shape: shape,
        backgroundColor: paper,
        headerForegroundColor: ink,
      ),
      timePickerTheme: TimePickerThemeData(
        shape: shape,
        backgroundColor: paper,
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: shape,
          side: BorderSide(color: line),
          minimumSize: const Size(44, 44),
        ),
      ),
      fontFamily: 'Inter',
      fontFamilyFallback: const [
        'Pretendard',
        'Apple SD Gothic Neo',
        'Noto Sans KR',
        'sans-serif',
      ],
      textTheme: TextTheme(
        headlineMedium: TextStyle(
          fontSize: 32,
          fontWeight: FontWeight.w800,
          letterSpacing: -1,
          color: ink,
        ),
        titleLarge: TextStyle(
          fontSize: 21,
          fontWeight: FontWeight.w700,
          color: ink,
        ),
        titleMedium: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: ink,
        ),
        bodyLarge: TextStyle(fontSize: 16, color: ink),
        bodyMedium: TextStyle(fontSize: 15, color: ink),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: paper,
        foregroundColor: ink,
        centerTitle: false,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(color: card, elevation: 0, shape: shape),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        errorMaxLines: 3,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        fillColor: scheme.surfaceContainerHighest,
        border: field,
        focusedBorder: field.copyWith(borderSide: BorderSide(color: brand)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(44, 44),
          shape: shape,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: brand,
        foregroundColor: paper,
        elevation: 2,
        shape: const CircleBorder(),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: card,
        selectedColor: scheme.secondaryContainer,
        side: BorderSide.none,
        shape: const StadiumBorder(),
      ),
      dialogTheme: DialogThemeData(backgroundColor: paper, shape: shape),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: paper,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: shape,
      ),
    );
  }
}

Future<void> showAppearance(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  useSafeArea: true,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (context) {
    final appearance = context.watch<Appearance>();
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('화면 설정', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final (mode, label, icon) in const [
                    (
                      ThemeMode.system,
                      '시스템 설정 따르기',
                      Icons.brightness_auto_outlined,
                    ),
                    (ThemeMode.light, '라이트 모드', Icons.light_mode_outlined),
                    (ThemeMode.dark, '다크 모드', Icons.dark_mode_outlined),
                  ])
                    ListTile(
                      leading: Icon(icon),
                      title: Text(label),
                      selected: appearance.mode == mode,
                      trailing: appearance.mode == mode
                          ? const Icon(Icons.check_rounded)
                          : null,
                      onTap: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        final ok = await appearance.choose(mode);
                        if (!ok && context.mounted) {
                          Navigator.pop(context);
                          messenger.showSnackBar(
                            const SnackBar(content: Text('화면 설정을 저장하지 못했어요.')),
                          );
                        }
                      },
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Card(
              margin: EdgeInsets.zero,
              child: ListTile(
                leading: const Icon(Icons.compare_outlined),
                title: const Text('다크패턴 예시'),
                subtitle: const Text('잘못된 계층 구조'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const ChoiceExample(),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text('사진은 서버에 저장돼요. 개인정보가 담긴 사진은 피해주세요.'),
          ],
        ),
      ),
    );
  },
);
