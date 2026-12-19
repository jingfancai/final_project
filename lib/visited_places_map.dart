import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'interactive_map.dart';
import 'destinations.dart';
import 'models.dart';
import 'trip_insights.dart';

/// C-6: one map for the visit history or a single destination preview.
class VisitedPlacesMap extends StatefulWidget {
  const VisitedPlacesMap({super.key, required this.items, this.markers})
    : focus = null;
  const VisitedPlacesMap.preview({super.key, required DestinationInfo place})
    : markers = null,
      focus = place,
      items = const [];
  final DestinationInfo? focus;
  final List<Item> items;
  final List<VisitedCity>? markers;
  @override
  State<VisitedPlacesMap> createState() => _VisitedPlacesMapState();
}

class _VisitedPlacesMapState extends State<VisitedPlacesMap> {
  final _transform = TransformationController();
  bool _offline = false;
  bool _tileFailed = false;
  Size _viewport = Size.zero;
  Offset? _tapPosition;

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  void _zoom(double factor) {
    final old = _transform.value;
    final previous = old.getMaxScaleOnAxis();
    final scale = (previous * factor).clamp(1.0, 8.0);
    final translation = old.getTranslation();
    final dx =
        (_viewport.width / 2 -
                (_viewport.width / 2 - translation.x) * scale / previous)
            .clamp(-_viewport.width * (scale - 1), 0.0);
    final dy =
        (_viewport.height / 2 -
                (_viewport.height / 2 - translation.y) * scale / previous)
            .clamp(-_viewport.height * (scale - 1), 0.0);
    // STATE: 지도 확대/이동 → 배경과 Marker에 동일한 변환; 세션 내 표시만 변경.
    _transform.value = Matrix4.diagonal3Values(scale, scale, 1)
      ..setTranslationRaw(dx, dy, 0);
  }

  Offset _position(VisitedCity city, Size size) => Offset(
    (city.destination.longitude! + 180) / 360 * size.width,
    (90 - city.destination.latitude!) / 180 * size.height,
  );

  Future<void> _showPlaces(
    BuildContext context,
    VisitedCity selectedCity,
  ) async {
    final nearby = [selectedCity];
    // STATE: 선택한 Marker → 현재 메모리의 도시·국가·여행 제목 Dialog.
    // C-7 P03 · P10: only the selected city contributes trips.
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(widget.focus == null ? '방문 장소' : '선택한 여행지'),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final city in nearby)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${city.destination.cityName} · ${city.destination.countryName}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        if (city.destination.region.isNotEmpty)
                          Text(city.destination.region),
                        if (widget.focus != null)
                          Text(
                            '${city.destination.latitude}, ${city.destination.longitude}',
                          ),
                        if (city.trips.isNotEmpty)
                          Text(
                            '여행 ${city.trips.length}개',
                            style: const TextStyle(
                              color: Color(0xFF687775),
                              fontSize: 12,
                            ),
                          ),
                        for (final trip in city.trips)
                          ListTile(
                            key: ValueKey('map-trip-${trip.id}'),
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(
                              Icons.luggage_outlined,
                              color: Color(0xFF2D7770),
                            ),
                            title: Text('• ${trip.title}'),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(trip.subtitle),
                                if (trip.tags.isNotEmpty)
                                  Text(trip.tags.join(' · ')),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('닫기'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final focus = widget.focus;
    final cities = focus == null
        ? widget.markers ?? visitedCities(widget.items, DateTime.now())
        : [if (focus.hasCoordinates) VisitedCity(focus)];
    final tiles = context.watch<TileFactory?>();
    final online = tiles != null && cities.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (focus == null)
          const Text(
            '방문 장소 지도',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: Color(0xFF183B3A),
            ),
          ),
        const SizedBox(height: 10),
        if (tiles != null && cities.isNotEmpty && !_offline)
          InteractiveTripMap(
            key: ValueKey(
              cities
                  .map(
                    (c) =>
                        '${c.destination.latitude},${c.destination.longitude}',
                  )
                  .join('|'),
            ),
            cities: cities,
            tiles: tiles,
            onSelect: (city) => _showPlaces(context, city),
            onOffline: () => setState(() {
              _offline = true;
            }),
            onFailure: () => setState(() {
              _offline = true;
              _tileFailed = true;
            }),
          )
        else ...[
          if (online) ...[
            if (_tileFailed) const Text('지도를 불러오지 못해 기본 지도를 표시해요.'),
            TextButton(
              onPressed: () => setState(() {
                _offline = false;
                _tileFailed = false;
              }),
              child: Text(_tileFailed ? '지도 다시 시도' : '온라인 지도 보기'),
            ),
          ],
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: AspectRatio(
                aspectRatio: 2,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final size = Size(
                      constraints.maxWidth,
                      constraints.maxHeight,
                    );
                    _viewport = size;
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: InteractiveViewer(
                        key: const ValueKey('visited-map-viewer'),
                        transformationController: _transform,
                        minScale: 1,
                        maxScale: 8,
                        child: Listener(
                          onPointerDown: (event) =>
                              _tapPosition = event.localPosition,
                          onPointerUp: (_) =>
                              scheduleMicrotask(() => _tapPosition = null),
                          onPointerCancel: (_) => _tapPosition = null,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned.fill(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: Image.asset(
                                    'assets/images/world_map.png',
                                    fit: BoxFit.fill,
                                    semanticLabel: '로컬 정적 세계 지도',
                                  ),
                                ),
                              ),
                              for (final city in cities)
                                Positioned(
                                  left: _position(city, size).dx - 18,
                                  top: _position(city, size).dy - 18,
                                  width: 36,
                                  height: 36,
                                  child: IconButton(
                                    key: ValueKey(
                                      'map-marker-${city.destination.cityKey}',
                                    ),
                                    tooltip:
                                        '${city.destination.cityName} · ${city.destination.countryName}',
                                    padding: EdgeInsets.zero,
                                    onPressed: () {
                                      final point = _tapPosition;
                                      // Overlapping hit targets resolve to the nearest visible city dot.
                                      final selected = point == null
                                          ? city
                                          : cities.reduce(
                                              (a, b) =>
                                                  (_position(a, size) - point)
                                                          .distance <=
                                                      (_position(b, size) -
                                                              point)
                                                          .distance
                                                  ? a
                                                  : b,
                                            );
                                      _showPlaces(context, selected);
                                    },
                                    icon: Container(
                                      width: 12,
                                      height: 12,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF2D7770),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: Colors.white,
                                          width: 2,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          Wrap(
            alignment: WrapAlignment.end,
            children: [
              IconButton(
                tooltip: '지도 축소',
                onPressed: () => _zoom(1 / 1.5),
                icon: const Icon(Icons.remove),
              ),
              IconButton(
                tooltip: '지도 확대',
                onPressed: () => _zoom(1.5),
                icon: const Icon(Icons.add),
              ),
              IconButton(
                tooltip: '지도 초기화',
                onPressed: () => _transform.value = Matrix4.identity(),
                icon: const Icon(Icons.fit_screen),
              ),
            ],
          ),
        ],
        if (focus == null) ...[
          const SizedBox(height: 8),
          Text(
            cities.isEmpty
                ? '표시할 방문 도시가 없어요. 위치 정보가 있는 도시만 표시해요.'
                : '표시된 도시 ${cities.length}개 · 확대·축소·드래그할 수 있어요. 표시를 눌러 여행을 확인하세요.',
            style: const TextStyle(fontSize: 11, color: Color(0xFF687775)),
          ),
          if (online && cities.length > 1)
            ExpansionTile(
              title: const Text('도시별 여행 보기'),
              children: [
                for (final city in cities)
                  TextButton(
                    onPressed: () => _showPlaces(context, city),
                    child: Text(
                      [
                        city.destination.cityName,
                        if (city.destination.region.isNotEmpty)
                          city.destination.region,
                        city.destination.countryName,
                      ].join(' · '),
                    ),
                  ),
              ],
            ),
        ],
      ],
    );
  }
}
