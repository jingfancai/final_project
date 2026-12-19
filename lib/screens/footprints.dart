import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../continents.dart';
import '../design.dart';
import '../models.dart';
import '../trip_store.dart';
import '../visited_places_map.dart';
import '../widgets.dart';

class Footprints extends StatefulWidget {
  const Footprints({super.key, required this.onSelect});
  final ValueChanged<Item> onSelect;
  @override
  State<Footprints> createState() => _FootprintsState();
}

class _FootprintsState extends State<Footprints> {
  int? year;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<TripStore>();
    final history = store.history;
    if (year != null && !history.annual.containsKey(year)) year = null;
    final stats = history.forYear(year);
    final countries = stats.ranking.length;
    final total = countriesByCode.length;
    final fraction = countries / total;
    final missing = stats.cityCount - stats.markers.length;
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: ListView(
        key: const PageStorageKey('footprints'),
        padding: const EdgeInsets.all(Booklet.gutter),
        children: [
          Text('나의 발자취', style: text.headlineMedium),
          const SizedBox(height: 6),
          Text('여행을 시작한 해를 기준으로 모았어요.', style: text.bodySmall),
          const SizedBox(height: 16),
          if (store.loading && store.items.isEmpty)
            const LoadingView(skeleton: true)
          else if (store.loadError != null && store.items.isEmpty)
            ErrorView(
              onRetry: store.reload,
              message: store.loadError.toString(),
            )
          else ...[
            if (store.loading) const LinearProgressIndicator(),
            if (store.loadError != null)
              TextButton(
                onPressed: store.reload,
                child: const Text('새로고침 실패 · 다시 시도'),
              ),
            SingleChildScrollView(
              key: const PageStorageKey<String>('footprint-years'),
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
                        key: ValueKey('footprint-year-$option'),
                        label: Text(option == null ? '전체' : '$option년'),
                        selected: year == option,
                        onSelected: (_) => setState(() => year = option),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainer,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Wrap(
                  spacing: 18,
                  runSpacing: 14,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Semantics(
                      label: '세계 탐험률',
                      child: SizedBox.square(
                        dimension: 88,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            TweenAnimationBuilder<double>(
                              tween: Tween(begin: 0.0, end: fraction),
                              duration: MediaQuery.disableAnimationsOf(context)
                                  ? Duration.zero
                                  : Booklet.motion,
                              builder: (context, progress, _) =>
                                  CircularProgressIndicator(
                                    value: progress,
                                    strokeWidth: 7,
                                    strokeCap: StrokeCap.round,
                                    backgroundColor: Theme.of(
                                      context,
                                    ).colorScheme.secondaryContainer,
                                  ),
                            ),
                            Center(
                              child: Text(
                                '${(fraction * 100).toStringAsFixed(1)}%',
                                style: text.titleMedium,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('세계 탐험률', style: text.titleLarge),
                        const SizedBox(height: 6),
                        Text(
                          '방문 국가 $countries개 · 도시 ${stats.cityCount}개',
                          style: text.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        Text('전체 $total개 국가·지역 기준', style: text.bodySmall),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 22),
            if (stats.trips.isEmpty)
              const EmptyView(message: '여행을 시작하면 이곳에 발자취가 남아요.')
            else ...[
              if (stats.markers.isNotEmpty) ...[
                const Wrap(
                  spacing: 16,
                  runSpacing: 6,
                  children: [
                    _MapKey('여행 중', Color(0xFF1877E8)),
                    _MapKey('완료', Color(0xFF176B60)),
                  ],
                ),
                const SizedBox(height: 10),
                VisitedPlacesMap(
                  key: ValueKey(year),
                  items: stats.trips,
                  markers: stats.markers,
                  onSelect: widget.onSelect,
                ),
              ] else
                const Text('지도에 표시할 위치 정보가 없어요.'),
              if (missing > 0) Text('좌표가 없는 도시 $missing곳은 지도에서 제외했어요.'),
              const SizedBox(height: 24),
              Text('방문한 국가와 지역', style: text.titleLarge),
              if (stats.ranking.isEmpty) const Text('국가 정보가 있는 기록이 없어요.'),
              for (final country in stats.ranking)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: Theme.of(
                      context,
                    ).colorScheme.surfaceContainer,
                    child: Text(country.code, style: text.labelLarge),
                  ),
                  title: Text(country.name, style: text.titleMedium),
                  trailing: Text('${country.visits}회'),
                ),
            ],
          ],
        ],
      ),
    );
  }
}

class _MapKey extends StatelessWidget {
  const _MapKey(this.label, this.color);
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.circle, size: 10, color: color),
      const SizedBox(width: 6),
      Text(label, style: Theme.of(context).textTheme.bodyMedium),
    ],
  );
}
