import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'trip_insights.dart';

// Keep OSM's projection but draw tiles and markers in one world only.
class _SingleWorld extends Crs {
  const _SingleWorld() : super(code: 'EPSG:3857', infinite: false);

  static const _osm = Epsg3857();

  @override
  Projection get projection => _osm.projection;

  @override
  (double, double) transform(double x, double y, double scale) =>
      _osm.transform(x, y, scale);

  @override
  (double, double) untransform(double x, double y, double scale) =>
      _osm.untransform(x, y, scale);

  @override
  (double, double) latLngToXY(LatLng point, double scale) =>
      _osm.latLngToXY(point, scale);

  @override
  LatLng offsetToLatLng(Offset point, double zoom) =>
      _osm.offsetToLatLng(point, zoom);

  @override
  Rect? getProjectedBounds(double zoom) => _osm.getProjectedBounds(zoom);
}

typedef TileFactory = TileProvider Function();

TileProvider osmTiles() =>
    NetworkTileProvider(attemptDecodeOfHttpErrorResponses: false);

LatLng markerPoint(VisitedCity city) =>
    LatLng(city.destination.latitude!, city.destination.longitude!);

/// Parent replaces this view when coordinates change, retaining the camera
/// during unrelated edits. TileLayer disposes its own provider.
class InteractiveTripMap extends StatefulWidget {
  const InteractiveTripMap({
    super.key,
    this.height = 226,
    required this.cities,
    required this.tiles,
    required this.onSelect,
    required this.onFailure,
    required this.onOffline,
  });
  final double height;
  final List<VisitedCity> cities;
  final TileFactory tiles;
  final ValueChanged<VisitedCity> onSelect;
  final VoidCallback onFailure, onOffline;

  @override
  State<InteractiveTripMap> createState() => _InteractiveTripMapState();
}

class _InteractiveTripMapState extends State<InteractiveTripMap> {
  final _controller = MapController();
  late final TileProvider _tiles;
  bool _reported = false;
  @override
  void initState() {
    super.initState();
    _tiles = widget.tiles();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _failed() {
    if (_reported || !mounted) return;
    _reported = true;
    scheduleMicrotask(() {
      if (mounted) widget.onFailure();
    });
  }

  void _zoom(double delta) {
    final camera = _controller.camera;
    _controller.move(
      camera.center,
      (camera.zoom + delta).clamp(0.0, 19.0).toDouble(),
    );
  }

  Future<void> _credits() async {
    final uri = Uri.https('www.openstreetmap.org', '/copyright');
    try {
      if (await launchUrl(uri)) return;
    } on Exception {
      // The URL remains available even when an external browser cannot open.
    }
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: SelectableText(uri.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final points = widget.cities.map(markerPoint).toList();
    final fit = CameraFit.coordinates(
      coordinates: points,
      padding: const EdgeInsets.all(30),
      maxZoom: 11,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: SizedBox(
            height: widget.height,
            width: double.infinity,
            child: FlutterMap(
              mapController: _controller,
              options: MapOptions(
                crs: const _SingleWorld(),
                backgroundColor: const Color(0xFFAAD3DF),
                cameraConstraint: CameraConstraint.containCenter(
                  bounds: LatLngBounds(
                    const LatLng(-85.0511, -180),
                    const LatLng(85.0511, 180),
                  ),
                ),
                initialCenter: points.first,
                initialZoom: 11,
                initialCameraFit: points.length > 1 ? fit : null,
                minZoom: 0,
                maxZoom: 19,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
              ),
              children: [
                ColorFiltered(
                  colorFilter: ColorFilter.mode(
                    Theme.of(context).brightness == Brightness.dark
                        ? const Color(0xFFABBBC6)
                        : Colors.white,
                    BlendMode.modulate,
                  ),
                  child: TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName:
                        'TravelBooklet/2.0 +https://github.com/jingfancai/final_project',
                    tileProvider: _tiles,
                    panBuffer: 0,
                    subdomains: const [],
                    errorTileCallback: (_, _, _) => _failed(),
                    evictErrorTileStrategy: EvictErrorTileStrategy.dispose,
                  ),
                ),
                MarkerLayer(
                  markers: [
                    for (final city in widget.cities)
                      Marker(
                        point: markerPoint(city),
                        width: 44,
                        height: 44,
                        child: IconButton(
                          key: ValueKey(
                            'map-marker-${city.destination.cityKey ?? city.destination.geoId}',
                          ),
                          tooltip:
                              '${city.destination.cityName} · ${city.destination.countryName}',
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: const Color(0xFF2D7770),
                          ),
                          onPressed: () => widget.onSelect(city),
                          icon: VisitSymbol(city: city),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 4),
              minimumSize: const Size(0, 28),
            ),
            onPressed: _credits,
            child: const Text(
              '© OpenStreetMap contributors',
              style: TextStyle(
                fontSize: 12,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
        ),
        Wrap(
          alignment: WrapAlignment.end,
          children: [
            IconButton(
              tooltip: '기본 지도 보기',
              onPressed: widget.onOffline,
              icon: const Icon(Icons.public),
            ),
            IconButton(
              tooltip: '지도 축소',
              onPressed: () => _zoom(-1),
              icon: const Icon(Icons.remove),
            ),
            IconButton(
              tooltip: '지도 확대',
              onPressed: () => _zoom(1),
              icon: const Icon(Icons.add),
            ),
            IconButton(
              tooltip: '지도 초기화',
              onPressed: () {
                if (points.length == 1) {
                  _controller.move(points.first, 11);
                } else {
                  _controller.fitCamera(fit);
                }
              },
              icon: const Icon(Icons.fit_screen),
            ),
          ],
        ),
      ],
    );
  }
}

/// A short pulse draws attention without continuously repainting the map.
class VisitSymbol extends StatelessWidget {
  const VisitSymbol({super.key, required this.city, this.dot = false});
  final VisitedCity city;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    final active = city.ongoingAt(DateTime.now());
    final color = active ? const Color(0xFF1877E8) : const Color(0xFF176B60);
    final symbol = dot
        ? Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
            ),
          )
        : Icon(Icons.location_on, color: color);
    if (!active) return symbol;
    return Semantics(
      label: '진행 중인 여행',
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.0, end: 1.0),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 4800),
        child: symbol,
        builder: (context, t, child) {
          final wave = (1 - math.cos(t * 6 * math.pi)) / 2;
          return DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.18 + wave * 0.13),
                  blurRadius: 4,
                  spreadRadius: 2 + wave * 5,
                ),
              ],
            ),
            child: child,
          );
        },
      ),
    );
  }
}
