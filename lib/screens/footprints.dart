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
          const Text('진행 중인 여행과 완료한 여행을 출발 연도별로 모았어요.'),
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
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '방문 국가 $countries개 · 도시 ${stats.cityCount}개',
                      style: text.titleMedium,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '세계 탐험률 ${(fraction * 100).toStringAsFixed(1)}%',
                      style: text.titleLarge,
                    ),
                    const SizedBox(height: 10),
                    LinearProgressIndicator(
                      value: fraction,
                      minHeight: 7,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '선택 기간 · 전체 $total개 국가·지역 중 $countries곳',
                      style: text.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            if (stats.trips.isEmpty)
              const EmptyView(message: '여행을 시작하면 이곳에 발자취가 남아요.')
            else ...[
              if (stats.markers.isNotEmpty) ...[
                const Text('파란색은 진행 중인 여행, 초록색은 완료한 여행이에요.'),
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
                  title: Text(country.name),
                  trailing: Text('${country.visits}회'),
                ),
            ],
          ],
        ],
      ),
    );
  }
}
