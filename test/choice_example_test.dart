import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mid_project_template/design.dart';
import 'package:mid_project_template/app_shell.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('동작 줄이기를 바꾸면 탭 강조 시간이 즉시 바뀐다', (t) async {
    for (final reduced in [false, true]) {
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
              child: AppShell(
                pages: [
                  for (var i = 0; i < 4; i++) (_) => const SizedBox.shrink(),
                ],
              ),
            ),
          ),
        ),
      );
      final highlight = find.descendant(
        of: find.byKey(const ValueKey('tab-0')),
        matching: find.byType(AnimatedContainer),
      );
      expect(
        t.widget<AnimatedContainer>(highlight).duration,
        reduced ? Duration.zero : Booklet.motion,
      );
    }
  });
  for (final brightness in Brightness.values) {
    testWidgets('설정에서 두 선택을 비교하고 닫으면 초기화된다 ($brightness)', (t) async {
      await t.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => Appearance(),
          child: MaterialApp(
            theme: Booklet.theme(brightness),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showAppearance(context),
                  child: const Text('설정'),
                ),
              ),
            ),
          ),
        ),
      );
      Future<void> press(String text) async {
        final target = find.text(text);
        await t.ensureVisible(target);
        await t.pumpAndSettle();
        await t.tap(target);
        await t.pumpAndSettle();
      }

      await press('설정');
      await press('다크패턴 예시');
      expect(find.widgetWithText(TextButton, '거절'), findsOneWidget);
      await press('동의');
      expect(find.text('연습 선택 · 동의'), findsOneWidget);
      await press('정직한 디자인 보기');
      expect(find.text('연습 선택 · 동의'), findsNothing);
      expect(
        t.getSize(find.widgetWithText(FilledButton, '거절')),
        t.getSize(find.widgetWithText(FilledButton, '동의')),
      );
      await press('거절');
      expect(find.text('연습 선택 · 거절'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      await press('다크패턴 예시');
      expect(find.text('연습 선택 · 거절'), findsNothing);
      expect(find.widgetWithText(TextButton, '거절'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
