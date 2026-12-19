import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'api.dart';
import 'destinations.dart';
import 'visited_places_map.dart';
import 'trip_insights.dart';
import 'weather.dart';
import 'weather_card.dart';

/// Both panels consume the exact selection, never a second lookup by name.
class PlaceInfo extends StatelessWidget {
  const PlaceInfo({
    super.key,
    required this.place,
    this.status = TripStatus.upcoming,
  });
  final TripStatus status;
  final DestinationInfo place;

  @override
  Widget build(BuildContext context) {
    if (!place.hasCoordinates) return const Text('위치 정보가 없어요.');
    final point = (lat: place.latitude!, lon: place.longitude!);
    final service = context.watch<WeatherService?>();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          <String>{
            place.cityName,
            if (place.region.isNotEmpty) place.region,
            place.countryName,
          }.join(' · '),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        VisitedPlacesMap.preview(key: ValueKey(point), place: place),
        if (status != TripStatus.past && service != null)
          WeatherCard(
            point: point,
            service: service,
            forecastDays: status == TripStatus.upcoming
                ? Weather.maxForecastDays
                : 3,
          ),
        const SizedBox(height: 12),
      ],
    );
  }
}
