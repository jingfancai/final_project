import 'package:flutter/material.dart';
import 'api.dart';
import 'weather.dart';

({String label, IconData icon}) weatherCondition(int code) => switch (code) {
  0 => (label: '맑음', icon: Icons.wb_sunny_outlined),
  1 => (label: '대체로 맑음', icon: Icons.wb_sunny_outlined),
  2 => (label: '구름 조금', icon: Icons.wb_cloudy_outlined),
  3 => (label: '흐림', icon: Icons.cloud_outlined),
  45 || 48 => (label: '안개', icon: Icons.blur_on),
  51 || 53 || 55 => (label: '이슬비', icon: Icons.grain),
  56 || 57 || 66 || 67 => (label: '어는 비', icon: Icons.ac_unit),
  61 || 63 || 65 => (label: '비', icon: Icons.water_drop_outlined),
  71 || 73 || 75 || 77 => (label: '눈', icon: Icons.ac_unit),
  80 || 81 || 82 => (label: '소나기', icon: Icons.umbrella_outlined),
  85 || 86 => (label: '눈 소나기', icon: Icons.ac_unit),
  95 => (label: '뇌우', icon: Icons.thunderstorm_outlined),
  96 || 99 => (label: '우박을 동반한 뇌우', icon: Icons.thunderstorm_outlined),
  _ => (label: '날씨 정보 미분류', icon: Icons.help_outline),
};

class WeatherCard extends StatefulWidget {
  const WeatherCard({
    super.key,
    required this.point,
    required this.service,
    this.forecastDays = 3,
  });
  final int forecastDays;
  final WeatherPoint point;
  final WeatherService service;
  @override
  State<WeatherCard> createState() => _WeatherCardState();
}

class _WeatherCardState extends State<WeatherCard> {
  late Future<Weather?> _request;
  @override
  void initState() {
    super.initState();
    _request = widget.service.load(widget.point);
  }

  @override
  void didUpdateWidget(WeatherCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.point != oldWidget.point ||
        widget.service != oldWidget.service) {
      _request = widget.service.load(widget.point);
    }
  }

  void _refresh() {
    setState(() {
      _request = widget.service.load(widget.point, refresh: true);
    });
  }

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainer,
      borderRadius: BorderRadius.circular(16),
    ),
    child: FutureBuilder<Weather?>(
      future: _request,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('현지 날씨를 불러오는 중…'),
              SizedBox(height: 8),
              LinearProgressIndicator(),
            ],
          );
        }
        final data = snapshot.data;
        if (snapshot.hasError || data == null) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(snapshot.hasError ? '날씨를 불러오지 못했어요.' : '현재 날씨 정보가 없어요.'),
              TextButton(onPressed: _refresh, child: const Text('날씨 다시 시도')),
            ],
          );
        }
        final condition = weatherCondition(data.code);
        final today = data.days.first;
        final forecast = data.forecast(widget.forecastDays);
        String temp(double n) => '${n.toStringAsFixed(1)}°C';
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '현지 현재 날씨',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '날씨 새로고침',
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh, size: 20),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Icon(condition.icon, color: Theme.of(context).colorScheme.primary),
                Text(
                  temp(data.temperature),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text(condition.label),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                Text('체감 ${temp(data.apparent)}'),
                Text('습도 ${data.humidity.round()}%'),
                Text('풍속 ${data.wind} km/h'),
                Text('오늘 최고 ${temp(today.high)}'),
                Text('최저 ${temp(today.low)}'),
              ],
            ),
            if (forecast.isNotEmpty) ...[
              const Divider(),
              Text('현지 기준 내일부터 ${widget.forecastDays}일 예보'),
            ],
            for (final day in forecast)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(day.date.substring(5).replaceAll('-', '/')),
                    Icon(weatherCondition(day.code).icon, size: 16),
                    Text(weatherCondition(day.code).label),
                    Text('${day.high.round()}° / ${day.low.round()}°'),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Text(
              '${data.time.replaceFirst('T', ' ')} · ${data.zone}\n현지 시각 기준 · Open-Meteo',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        );
      },
    ),
  );
}
