import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'trip_statistics.dart';
import 'continents.dart';

const _colors = [
  Color(0xFF176B60),
  Color(0xFFDD865F),
  Color(0xFF517DA6),
  Color(0xFFB69235),
  Color(0xFF99698B),
  Color(0xFF75A65E),
  Color(0xFF85908E),
];

Color _tone(BuildContext context, int index) {
  final scheme = Theme.of(context).colorScheme;
  if (index == 0) return scheme.primary;
  final color = _colors[index];
  return scheme.brightness == Brightness.dark
      ? Color.lerp(color, Colors.white, .22)!
      : color;
}

class StatisticsCharts extends StatelessWidget {
  const StatisticsCharts({
    super.key,
    required this.stats,
    required this.history,
    required this.year,
  });
  final TripStatistics stats;
  final TripHistory history;
  final int? year;

  Widget _panel(BuildContext context, String title, Widget body) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 14),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainer,
      borderRadius: BorderRadius.circular(22),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 18,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 12),
        body,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    children: [
      _panel(
        context,
        '연도별 여행 횟수',
        history.annual.isEmpty
            ? const Text('아직 시작한 여행이 없어요.')
            : _AnnualChart(annual: history.annual, year: year),
      ),
      _panel(
        context,
        '대륙별 방문 도시 분포',
        stats.cityCount == 0
            ? const Text('도시 정보가 있는 여행이 없어요.')
            : _Regions(stats: stats, key: ValueKey(year)),
      ),
      _panel(
        context,
        '가장 많이 방문한 국가',
        stats.ranking.isEmpty
            ? const Text('국가 정보가 있는 여행이 없어요.')
            : Column(
                children: [
                  for (final country in stats.ranking.take(5))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Text(
                                '${country.rank}위  ',
                                style: TextStyle(
                                  color: _tone(context, 0),
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Expanded(child: Text(country.name)),
                              Text('${country.visits}회'),
                            ],
                          ),
                          const SizedBox(height: 6),
                          LinearProgressIndicator(
                            value: country.visits / stats.ranking.first.visits,
                            minHeight: 7,
                            borderRadius: BorderRadius.circular(10),
                            color: _tone(context, 0),
                            backgroundColor: Theme.of(
                              context,
                            ).colorScheme.secondaryContainer,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
      ),
    ],
  );
}

class _AnnualChart extends StatefulWidget {
  const _AnnualChart({required this.annual, required this.year});
  final Map<int, int> annual;
  final int? year;
  @override
  State<_AnnualChart> createState() => _AnnualChartState();
}

class _AnnualChartState extends State<_AnnualChart> {
  int? hovered;
  int? selected;
  @override
  void didUpdateWidget(_AnnualChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.year != widget.year || oldWidget.annual != widget.annual) {
      hovered = null;
      selected = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final annual = widget.annual;
    final years = annual.keys.toList();
    final step = (annual.values.reduce(math.max) / 4).ceilToDouble();
    final focus = hovered ?? selected ?? widget.year;
    const hidden = AxisTitles(sideTitles: SideTitles(showTitles: false));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '전체 기간 · 출발 연도 기준 (회)',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              height: 185,
              width: math.max(box.maxWidth, 44.0 + years.length * 62),
              child: BarChart(
                BarChartData(
                  minY: 0,
                  maxY: step * 4,
                  gridData: FlGridData(
                    drawVerticalLine: false,
                    horizontalInterval: step,
                  ),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: hidden,
                    rightTitles: hidden,
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 34,
                        interval: step,
                        getTitlesWidget: (v, _) => Text(
                          '${v.toInt()}',
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 27,
                        getTitlesWidget: (v, _) => Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            '${v.toInt()}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                    ),
                  ),
                  barTouchData: BarTouchData(
                    handleBuiltInTouches: false,
                    touchCallback: (event, response) {
                      final index = response?.spot?.touchedBarGroupIndex;
                      final hit =
                          index != null && index >= 0 && index < years.length
                          ? years[index]
                          : null;
                      if (event is FlPointerHoverEvent ||
                          event is FlPointerExitEvent) {
                        final next = event is FlPointerExitEvent ? null : hit;
                        if (hovered != next) setState(() => hovered = next);
                      } else if (event is FlTapUpEvent && hit != null) {
                        setState(() => selected = hit);
                      }
                    },
                  ),
                  barGroups: [
                    for (final year in years)
                      BarChartGroupData(
                        x: year,
                        barRods: [
                          BarChartRodData(
                            toY: annual[year]!.toDouble(),
                            width: 28,
                            color: focus == year
                                ? _tone(context, 1)
                                : _tone(context, 0),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(9),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 200),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          focus == null
              ? '막대에 마우스를 올리거나 누르면 여행 횟수를 볼 수 있어요.'
              : '$focus년 · ${annual[focus]}회',
          key: const ValueKey('annual-selection'),
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ],
    );
  }
}

class _Regions extends StatefulWidget {
  const _Regions({super.key, required this.stats});
  final TripStatistics stats;

  @override
  State<_Regions> createState() => _RegionsState();
}

class _RegionsState extends State<_Regions> {
  String? active;

  void select(String? region) {
    if (active != region) setState(() => active = region);
  }

  @override
  Widget build(BuildContext context) {
    final stats = widget.stats;
    final visible = continents.where(stats.cityLabels.containsKey).toList();
    final selected = visible.contains(active) ? active : null;
    return Column(
      children: [
        Center(
          child: SizedBox.square(
            dimension: 172,
            child: Stack(
              alignment: Alignment.center,
              children: [
                PieChart(
                  PieChartData(
                    pieTouchData: PieTouchData(
                      touchCallback: (event, response) {
                        if (event is FlPointerExitEvent) {
                          select(null);
                        } else if (event is FlPointerHoverEvent ||
                            event is FlTapUpEvent) {
                          final i =
                              response?.touchedSection?.touchedSectionIndex;
                          select(
                            i != null && i >= 0 && i < visible.length
                                ? visible[i]
                                : null,
                          );
                        }
                      },
                    ),
                    centerSpaceRadius: 55,
                    sectionsSpace: 2,
                    startDegreeOffset: -90,
                    sections: [
                      for (final (i, name) in continents.indexed)
                        if (stats.distribution[name]! > 0)
                          PieChartSectionData(
                            value: stats.distribution[name]!.toDouble(),
                            color: _tone(context, i),
                            radius: selected == name ? 30 : 26,
                            showTitle: false,
                          ),
                    ],
                  ),
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 200),
                ),
                SizedBox(
                  width: 90,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${stats.cityCount}개 도시',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (selected case final String region)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.secondaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$region · ${stats.distribution[region]}개 도시',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                for (final label in stats.cityLabels[region]!) Text(label),
              ],
            ),
          ),
        const SizedBox(height: 12),
        for (final (i, name) in continents.indexed)
          if (name != '미분류' || stats.distribution[name]! > 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: stats.distribution[name] == 0
                    ? null
                    : () => select(active == name ? null : name),
                child: AnimatedContainer(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 6,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: selected == name
                        ? Theme.of(context).colorScheme.secondaryContainer
                        : Colors.transparent,
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.circle, size: 11, color: _tone(context, i)),
                      const SizedBox(width: 8),
                      Expanded(child: Text(name)),
                      Text(
                        '${stats.distribution[name]}개 · ${stats.percent(name).toStringAsFixed(1)}%',
                      ),
                    ],
                  ),
                ),
              ),
            ),
      ],
    );
  }
}
