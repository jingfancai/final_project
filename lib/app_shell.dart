import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import 'design.dart';
import 'package:flutter/services.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.pages});
  final List<WidgetBuilder> pages;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int index = 0;
  final visited = {0};
  final history = <int>[];
  static const tabs = [
    ('홈', Icons.home_outlined),
    ('탐색', Icons.explore_outlined),
    ('발자취', Icons.public_outlined),
    ('통계', Icons.bar_chart_outlined),
  ];

  void select(int next, {bool back = false}) {
    if (index == next) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (!back) HapticFeedback.selectionClick();
    setState(() {
      if (!back) {
        history.remove(next);
        history.add(index);
      }
      visited.add(next);
      index = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final show =
        ModalRoute.isCurrentOf(context) != false &&
        MediaQuery.viewInsetsOf(context).bottom == 0;
    return PopScope<void>(
      canPop: history.isEmpty,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && history.isNotEmpty) {
          select(history.removeLast(), back: true);
        }
      },
      child: Scaffold(
        extendBody: true,
        body: IndexedStack(
          index: index,
          children: [
            for (var i = 0; i < tabs.length; i++)
              if (visited.contains(i))
                TickerMode(
                  enabled: index == i,
                  child: ExcludeFocus(
                    excluding: index != i,
                    child: PrimaryScrollController.none(
                      child: HeroMode(
                        enabled: index == i,
                        child: Builder(builder: widget.pages[i]),
                      ),
                    ),
                  ),
                )
              else
                const SizedBox.shrink(),
          ],
        ),
        bottomNavigationBar: !show
            ? null
            : SafeArea(
                top: false,
                minimum: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                child: Align(
                  heightFactor: 1,
                  alignment: Alignment.bottomCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(40),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 23, sigmaY: 23),
                        child: Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color:
                                (dark
                                        ? colors.surfaceContainer
                                        : colors.surface)
                                    .withValues(alpha: dark ? .72 : .78),
                            borderRadius: BorderRadius.circular(40),
                            border: Border.all(
                              color: dark
                                  ? Colors.white12
                                  : colors.outlineVariant.withValues(
                                      alpha: .65,
                                    ),
                            ),
                          ),
                          child: Row(
                            children: [
                              for (final (i, tab) in tabs.indexed)
                                Expanded(
                                  child: Semantics(
                                    button: true,
                                    selected: index == i,
                                    child: GestureDetector(
                                      key: ValueKey('tab-$i'),
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () => select(i),
                                      child: MouseRegion(
                                        cursor: SystemMouseCursors.click,
                                        child: AnimatedContainer(
                                          duration:
                                              MediaQuery.disableAnimationsOf(
                                                context,
                                              )
                                              ? Duration.zero
                                              : Booklet.motion,
                                          curve: Curves.easeOutCubic,
                                          height: 56,
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(
                                              30,
                                            ),
                                            color: colors.primary.withValues(
                                              alpha: index == i ? 0.13 : 0,
                                            ),
                                          ),
                                          child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Icon(
                                                tab.$2,
                                                size: 23,
                                                color: index == i
                                                    ? colors.primary
                                                    : colors.onSurface,
                                              ),
                                              const SizedBox(height: 2),
                                              Flexible(
                                                child: FittedBox(
                                                  fit: BoxFit.scaleDown,
                                                  child: Text(
                                                    tab.$1,
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      fontWeight: index == i
                                                          ? FontWeight.w700
                                                          : FontWeight.w500,
                                                      color: index == i
                                                          ? colors.primary
                                                          : colors.onSurface,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
