// 화면 C — 여행 추억 카드 · 디자인 가이드 대응표
// C-1 SafeArea + SingleChildScrollView · 여행 통계 탭 · P03
// C-2 Text · 여행 제목과 회고 안내 · P02
// C-3 Row + _StatCard · 여행 통계 카드 · P01
// C-4 Text · 전체 여행 제목 · P06
// C-5 Material + NetImage · 여행 회고 선택 카드 · P04 · P06
// C-6 VisitedPlacesMap · 방문 장소 지도 · P02 · P06
// C-7 AlertDialog · 방문 도시와 여행 목록 · P03 · P10
// C-8 TravelMemoryDialog · 여행 추억 카드 · P02 · P06
// C-9 FilledButton · 추억 카드 PNG 내보내기 · P03 · P09
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../trip_store.dart';
import '../trip_statistics.dart';
import '../statistics_charts.dart';
import '../models.dart';
import '../widgets.dart';
import '../trip_insights.dart';
import '../visited_places_map.dart';
import '../travel_memory_card.dart';

class ResultSheet extends StatefulWidget {
  const ResultSheet({
    super.key,
    this.embedded = false,
    required this.items,
    required this.onSelect,
  });

  final bool embedded;
  final List<Item> items;
  final ValueChanged<Item> onSelect;

  @override
  State<ResultSheet> createState() => _ResultSheetState();
}

class _ResultSheetState extends State<ResultSheet> {
  int? _year;
  TripHistory? _preview;
  late final Timer _clock;
  @override
  void initState() {
    super.initState();
    var day = DateUtils.dateOnly(DateTime.now());
    _clock = Timer.periodic(const Duration(minutes: 1), (_) {
      final today = DateUtils.dateOnly(DateTime.now());
      if (today != day) {
        day = today;
        setState(() => _preview = null);
      }
    });
  }

  @override
  void didUpdateWidget(ResultSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items != widget.items) _preview = null;
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final store = context.watch<TripStore?>();
    final activeItems =
        store?.items ?? widget.items.where((item) => !item.deleted).toList();
    if (store != null && activeItems.isEmpty) {
      if (store.loading) {
        return const SizedBox(height: 240, child: LoadingView());
      }
      if (store.loadError != null) {
        return SizedBox(
          height: 280,
          child: ErrorView(
            message: store.loadError.toString(),
            onRetry: store.reload,
          ),
        );
      }
    }
    final history =
        store?.history ??
        (_preview ??= TripHistory(activeItems, DateTime.now()));
    // An unavailable year resets the filter even if a reload brings it back.
    if (_year != null && !history.annual.containsKey(_year)) {
      _year = null;
    }
    final year = _year;
    final stats = history.forYear(year);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: widget.embedded
              ? double.infinity
              : MediaQuery.sizeOf(context).height * .85,
        ),
        child: SingleChildScrollView(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, widget.embedded ? 20 : 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.auto_awesome,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'TRAVEL RECAP',
                      style: TextStyle(
                        letterSpacing: 1.4,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                Text(
                  '나의 여행 통계',
                  style: text.headlineMedium?.copyWith(
                    fontSize: widget.embedded ? 32 : 25,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '여행을 시작한 날부터 통계에 반영해요. 진행 중인 여행은 오늘까지의 일수만 계산해요.\n전체 일정 중 진행 ${history.ongoing}건 · 예정 ${history.upcoming}건',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 13,
                  ),
                ),
                if (history.unknown > 0)
                  Text('날짜 미정 ${history.unknown}건은 제외했어요.'),
                if (store?.loading == true) const LinearProgressIndicator(),
                if (store != null &&
                    (store.loadError != null || store.skippedRecords > 0))
                  TextButton(
                    onPressed: store.reload,
                    child: Text(
                      store.loadError != null
                          ? '새로고침 실패 · 다시 시도'
                          : '읽지 못한 여행 ${store.skippedRecords}건 · 다시 시도',
                    ),
                  ),
                const SizedBox(height: 12),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final option in <int?>[
                        null,
                        ...history.annual.keys.toList().reversed,
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            key: ValueKey('stats-year-$option'),
                            label: Text(option == null ? '전체' : '$option년'),
                            selected: year == option,
                            selectedColor: Theme.of(
                              context,
                            ).colorScheme.secondaryContainer,
                            onSelected: (_) => setState(() => _year = option),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _StatCard(
                        icon: Icons.luggage_outlined,
                        number: '${stats.trips.length}',
                        label: '총 여행 횟수',
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _StatCard(
                        icon: Icons.public,
                        number: '${stats.ranking.length}',
                        label: '방문 국가 수',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _StatCard(
                        icon: Icons.location_city_outlined,
                        number: '${stats.cityCount}',
                        label: '방문 도시 수',
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _StatCard(
                        icon: Icons.calendar_today_outlined,
                        number: '${stats.days}',
                        label: '총 여행 일수',
                      ),
                    ),
                  ],
                ),
                StatisticsCharts(stats: stats, history: history, year: year),
                const SizedBox(height: 20),
                if (!widget.embedded) ...[
                  if (stats.cityCount > stats.markers.length)
                    Text(
                      '위치 정보가 없는 도시 ${stats.cityCount - stats.markers.length}곳은 지도에서 제외했어요.',
                    ),
                  VisitedPlacesMap(
                    key: ValueKey(year),
                    items: stats.trips,
                    markers: stats.markers,
                  ),
                  const SizedBox(height: 20),
                ],
                Text(
                  'ALL MY TRIPS',
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 1.2,
                    fontWeight: FontWeight.w800,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 10),

                // 全部旅行列表
                ListView.separated(
                  physics: const NeverScrollableScrollPhysics(),
                  shrinkWrap: true,
                  itemCount: activeItems.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final item = activeItems[index];

                    return Material(
                      color: Theme.of(context).colorScheme.surfaceContainer,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => widget.onSelect(item),
                        child: Padding(
                          padding: const EdgeInsets.all(9),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: SizedBox(
                                  width: 64,
                                  height: 64,
                                  child: NetImage(item.photoUrl),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.onSurface,
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      item.subtitle,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                    TextButton.icon(
                                      key: ValueKey('create-memory-${item.id}'),
                                      onPressed:
                                          canCreateMemory(item, DateTime.now())
                                          ? () =>
                                                showTravelMemory(context, item)
                                          : null,
                                      icon: const Icon(
                                        Icons.auto_awesome,
                                        size: 16,
                                      ),
                                      label: const Text('여행 추억 카드 만들기'),
                                    ),
                                    if (!canCreateMemory(item, DateTime.now()))
                                      Text(
                                        memoryRestriction,
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: Theme.of(
                                            context,
                                          ).colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.chevron_right,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),

                const SizedBox(height: 8),

                if (!widget.embedded)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('닫기'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.number,
    required this.label,
  });

  final IconData icon;
  final String number;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    number,
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
