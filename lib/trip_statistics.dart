import 'dart:collection';
import 'continents.dart';
import 'models.dart';
import 'trip_insights.dart';

typedef CountryRank = ({String code, String name, int visits, int rank});

/// A single pass over confirmed records groups started trips by departure year.
class TripHistory {
  TripHistory(Iterable<Item> items, DateTime now)
    : day = DateTime.utc(now.year, now.month, now.day) {
    final seen = <int>{};
    for (final item in items) {
      if (item.deleted || !seen.add(item.id)) continue;
      final range = TripDates.fromItem(item);
      if (range == null) {
        unknown++;
        continue;
      }
      if (range.start.isAfter(day)) {
        upcoming++;
        continue;
      }
      final inProgress = !range.end.isBefore(day);
      if (inProgress) ongoing++;
      final days = inProgress
          ? day.difference(range.start).inDays + 1
          : range.days;
      final year = range.start.year;
      annual[year] = (annual[year] ?? 0) + 1;
      _started.add((item: item, year: year, days: days));
    }
  }
  final DateTime day;
  final annual = SplayTreeMap<int, int>();
  final _started = <({Item item, int year, int days})>[];
  int get completed => _started.length - ongoing;
  int upcoming = 0, ongoing = 0, unknown = 0;
  final _cache = <int?, TripStatistics>{};
  TripStatistics forYear([int? year]) => _cache.putIfAbsent(
    year,
    () =>
        TripStatistics._(_started.where((r) => year == null || r.year == year)),
  );
}

class TripStatistics {
  TripStatistics._(Iterable<({Item item, int year, int days})> rows) {
    final counts = <String, int>{};
    for (final r in rows) {
      trips.add(r.item);
      days += r.days;
      final codes = <String>{
        for (final p in r.item.places) p.countryCode.toUpperCase(),
      };
      if (r.item.destinationInfo == null) {
        codes.add(r.item.countryCode.trim().toUpperCase());
      }
      for (final code in codes.where(countriesByCode.containsKey)) {
        counts[code] = (counts[code] ?? 0) + 1;
      }
    }
    final ordered = counts.keys.toList()
      ..sort((a, b) {
        final diff = counts[b]!.compareTo(counts[a]!);
        return diff != 0 ? diff : a.compareTo(b);
      });
    for (final code in ordered) {
      final visits = counts[code]!;
      final rank = ranking.isNotEmpty && ranking.last.visits == visits
          ? ranking.last.rank
          : ranking.length + 1;
      ranking.add((
        code: code,
        name: countriesByCode[code]!.name,
        visits: visits,
        rank: rank,
      ));
    }
    final cities = groupCities(trips);
    cityCount = cities.length;
    for (final city in cities) {
      final p = city.destination;
      final region =
          countriesByCode[p.countryCode.toUpperCase()]?.continent ?? '미분류';
      distribution[region] = distribution[region]! + 1;
      final country = countriesByCode[p.countryCode.toUpperCase()]?.name ??
          p.countryName;
      cityLabels.putIfAbsent(region, () => []).add('$country · ${p.cityName}');
      if (p.hasCoordinates) markers.add(city);
    }
  }
  final trips = <Item>[];
  int days = 0, cityCount = 0;
  final markers = <VisitedCity>[];
  final ranking = <CountryRank>[];
  final cityLabels = <String, List<String>>{};
  final distribution = {for (final region in continents) region: 0};
  double percent(String region) =>
      cityCount == 0 ? 0 : 100 * (distribution[region] ?? 0) / cityCount;
}
