// E-1 SafeArea + CustomScrollView · 여행지 추천 · P03 · P10
// E-2 Wrap + ChoiceChip · 여행 테마 선택 · P04 · P06
// E-3 ListTile + NetImage + TextButton · 추천 여행 추가 · P05 · P07
// E-4 TextField · 여행지 키워드 검색 · P01 · P07
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../api.dart';
import '../destination_search.dart';
import '../destinations.dart';
import '../widgets.dart';

class TripSuggestion {
  const TripSuggestion(this.destination, this.theme, [this.place]);
  final DestinationInfo? place;
  final String destination;
  final String theme;
  String get title => '$destination 여행';
}

class RecommendationsDialog extends StatefulWidget {
  const RecommendationsDialog({super.key, this.onPlan, this.lookup = geocode});
  final ValueChanged<TripSuggestion>? onPlan;
  final PlaceLookup lookup;
  @override
  State<RecommendationsDialog> createState() => _RecommendationsDialogState();
}

class _RecommendationsDialogState extends State<RecommendationsDialog> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => DestinationSearch(lookup: widget.lookup),
      child: Consumer<DestinationSearch>(
        builder: (context, state, _) => _dialog(context, state),
      ),
    );
  }

  Widget _dialog(BuildContext context, DestinationSearch state) {
    final results = [...state.remote, ...state.local];
    void choose(TripSuggestion suggestion) {
      if (widget.onPlan != null) {
        FocusScope.of(context).unfocus();
        widget.onPlan!(suggestion);
      } else {
        Navigator.pop(context, suggestion);
      }
    }

    final content = CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('전체에서 전 세계를 검색해요. 테마는 기본 목록에만 적용돼요.'),
              TextField(
                // E-4 P07
                key: const ValueKey('destination-search'),
                controller: _search,
                decoration: InputDecoration(
                  labelText: '도시·국가·테마 검색',
                  suffixIcon: IconButton(
                    tooltip: '검색 지우기',
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      _search.clear();
                      state.update('', state.theme);
                    },
                  ),
                ),
                // STATE: 키워드 입력 → 로컬 카탈로그 결과 즉시 갱신.
                onChanged: (text) => state.update(text, state.theme),
              ),
              Wrap(
                // E-2 P06
                spacing: 8,
                children: [
                  for (final theme in ['전체', '문화', '자연', '도시'])
                    ChoiceChip(
                      label: Text(theme),
                      selected: theme == state.theme,
                      onSelected: (_) => state.update(_search.text, theme),
                    ),
                ],
              ),
              if (state.validation != null) Text(state.validation!),
              if (state.loading)
                const LinearProgressIndicator(semanticsLabel: '세계 여행지 검색 중'),
              if (state.failed) ...[
                const Text('세계 검색에 실패했어요. 기본 목록에서 검색한 결과를 표시해요.'),
                TextButton(
                  onPressed: () => state.update(_search.text, state.theme),
                  child: const Text('다시 시도'),
                ),
              ],
              if (state.query.isNotEmpty && state.theme == '전체')
                const Text(
                  '세계 검색 · Open-Meteo / GeoNames (CC BY 4.0)',
                  style: TextStyle(fontSize: 12),
                ),
              if (state.query.isNotEmpty)
                Text(
                  state.loading ? '세계 검색 중…' : '검색 결과 ${results.length}개',
                  key: const ValueKey('destination-count'),
                ),
            ],
          ),
        ),
        if (results.isEmpty &&
            !state.failed &&
            !state.loading &&
            state.validation == null)
          const SliverToBoxAdapter(
            child: Text('검색 결과가 없어요. 영문 지명이나 다른 테마로 검색해 보세요.'),
          )
        else
          SliverList.builder(
            itemCount: results.length,
            itemBuilder: (_, index) {
              final destination = results[index];
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (index == state.remote.length && state.query.isNotEmpty)
                    const Text('기본 목록'),
                  if (destination.geoId == null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(17),
                      child: AspectRatio(
                        aspectRatio: 16 / 9,
                        child: NetImage(destination.photoUrl),
                      ),
                    ),
                  ListTile(
                    // E-3 P07
                    contentPadding: EdgeInsets.zero,
                    title: Text(destination.cityName),
                    subtitle: destination.geoId != null
                        ? Text(
                            [
                              if (destination.region.isNotEmpty)
                                destination.region,
                              destination.countryName,
                              '${destination.latitude}, ${destination.longitude}',
                            ].join(' · '),
                          )
                        : Text(
                            '${destination.countryName} · ${destination.themes.join(' · ')}',
                          ),
                    trailing: TextButton(
                      key: ValueKey(
                        'suggest-${destination.geoId ?? destination.cityName}',
                      ),
                      onPressed: () => choose(
                        TripSuggestion(
                          destination.geoId == null
                              ? destination.cityName
                              : {
                                  destination.cityName,
                                  if (destination.region.isNotEmpty)
                                    destination.region,
                                  destination.countryName,
                                }.join(', '),
                          state.theme != '전체'
                              ? state.theme
                              : destination.themes.firstOrNull ?? '',
                          destination.geoId == null ? null : destination,
                        ),
                      ),
                      child: const Text('여행 계획'),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              );
            },
          ),
      ],
    );
    if (widget.onPlan != null) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('탐색', style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 14),
              Expanded(child: content),
            ],
          ),
        ),
      );
    }
    return AlertDialog(
      // E-1 P10
      title: const Text('여행지 추천'),
      content: SizedBox(
        width: 480,
        height: MediaQuery.sizeOf(context).height * .6,
        child: content,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('닫기'),
        ),
      ],
    );
  }
}
