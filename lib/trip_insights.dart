// STATE: 검색·정렬·날짜 분류·도시/국가 집계는 현재 메모리 데이터의 실제 로직이다.
// 저장이 확인된 TripStore 목록을 기준으로 계산한다.
import 'models.dart';
import 'destinations.dart';

enum TripSort { newest, oldest, title }

enum TripStatus { upcoming, ongoing, past, unknown }

/// Supports the existing subtitle format, including abbreviated end dates.
class TripDates {
  const TripDates(this.start, this.end);

  final DateTime start;
  final DateTime end;

  static TripDates? fromItem(Item item) {
    if (item.startDate.isEmpty && item.endDate.isEmpty) {
      return parse(item.subtitle);
    }
    if (item.startDate.isEmpty || item.endDate.isEmpty) return null;
    return parse(
      '${item.startDate.replaceAll('-', '.')} – ${item.endDate.replaceAll('-', '.')}',
    );
  }

  int get days => end.difference(start).inDays + 1;

  static TripDates? parse(String subtitle) {
    final match = RegExp(
      r'^(\d{4})\.(\d{1,2})\.(\d{1,2})'
      r'(?:\s*[–-]\s*(?:(\d{4})\.)?(\d{1,2})\.(\d{1,2}))?'
      r'(?=\s*(?:·|$))',
    ).firstMatch(subtitle.trim());
    if (match == null) return null;
    final year = int.parse(match[1]!);
    final month = int.parse(match[2]!);
    final day = int.parse(match[3]!);
    final endMonth = int.tryParse(match[5] ?? '') ?? month;
    final endDay = int.tryParse(match[6] ?? '') ?? day;
    final endYear =
        int.tryParse(match[4] ?? '') ?? (endMonth < month ? year + 1 : year);
    // UTC calendar dates avoid daylight-saving changes affecting day counts.
    final start = DateTime.utc(year, month, day);
    final end = DateTime.utc(endYear, endMonth, endDay);
    if (start.year != year ||
        start.month != month ||
        start.day != day ||
        end.year != endYear ||
        end.month != endMonth ||
        end.day != endDay ||
        end.isBefore(start)) {
      return null;
    }
    return TripDates(start, end);
  }
}

TripStatus tripStatus(Item item, DateTime today) {
  final dates = TripDates.fromItem(item);
  if (dates == null) return TripStatus.unknown;
  final date = DateTime.utc(today.year, today.month, today.day);
  if (dates.start.isAfter(date)) return TripStatus.upcoming;
  if (dates.end.isBefore(date)) return TripStatus.past;
  return TripStatus.ongoing;
}

List<Item> selectTrips(
  List<Item> items, {
  required String query,
  required Set<int> favorites,
  required bool favoritesOnly,
  required TripSort sort,
}) {
  final terms = query.trim().toLowerCase().split(RegExp(r'\s+'));
  final selected = items.where((item) {
    final text =
        '${item.title} ${item.displayTitle} ${item.subtitle} ${item.tags.join(' ')}'
            .toLowerCase();
    return !item.deleted &&
        (!favoritesOnly || favorites.contains(item.id)) &&
        terms.every(text.contains);
  }).toList();
  selected.sort((a, b) {
    int order;
    if (sort == TripSort.title) {
      order = a.displayTitle.toLowerCase().compareTo(
        b.displayTitle.toLowerCase(),
      );
    } else {
      final aDate = TripDates.fromItem(a)?.start;
      final bDate = TripDates.fromItem(b)?.start;
      if (aDate == null && bDate != null) return 1;
      if (bDate == null && aDate != null) return -1;
      order = aDate == null ? 0 : aDate.compareTo(bDate!);
      if (sort == TripSort.newest) order = -order;
    }
    return order != 0 ? order : a.id.compareTo(b.id);
  });
  return selected;
}

class TripSummary {
  TripSummary(List<Item> items, Set<int> favorites, DateTime today)
    : this._(items.where((item) => !item.deleted).toList(), favorites, today);

  TripSummary._(List<Item> items, Set<int> favorites, DateTime today)
    : total = items.length,
      favoriteCount = items.where((item) => favorites.contains(item.id)).length,
      upcoming = items
          .where((item) => tripStatus(item, today) == TripStatus.upcoming)
          .length,
      ongoing = items
          .where((item) => tripStatus(item, today) == TripStatus.ongoing)
          .length,
      past = items
          .where((item) => tripStatus(item, today) == TripStatus.past)
          .length,
      unknown = items
          .where((item) => tripStatus(item, today) == TripStatus.unknown)
          .length,
      visitedCountries = _visitedDestinations(
        items,
        today,
      ).map((destination) => destination.countryCode).toSet().length,
      visitedCities = _visitedDestinations(
        items,
        today,
      ).map((destination) => destination.cityKey).nonNulls.toSet().length,
      days = items.fold(
        0,
        (sum, item) => sum + (TripDates.fromItem(item)?.days ?? 0),
      );

  final int total;
  final int favoriteCount;
  final int upcoming;
  final int ongoing;
  final int past;
  final int unknown;
  final int days;
  final int visitedCountries;
  final int visitedCities;
}

// City and country counts must use identical visit eligibility rules.
Iterable<DestinationInfo> _visitedDestinations(
  List<Item> items,
  DateTime today,
) => items
    .where((item) => isVisitedTrip(item, today))
    .expand((item) => item.places);

/// Shared by statistics and the local map: valid dates, already started, not deleted.
bool isVisitedTrip(Item item, DateTime today) =>
    !item.deleted &&
    [TripStatus.ongoing, TripStatus.past].contains(tripStatus(item, today));

class VisitedCity {
  VisitedCity(this.destination);
  final DestinationInfo destination;
  final List<Item> trips = [];
  bool ongoingAt(DateTime day) =>
      trips.any((trip) => tripStatus(trip, day) == TripStatus.ongoing);
}

/// One marker per canonical city; aliases share a key, regions stay excluded.
List<VisitedCity> visitedCities(List<Item> items, DateTime today) {
  return groupCities(
    items.where((item) => isVisitedTrip(item, today)),
  ).where((city) => city.destination.hasCoordinates).toList();
}

/// One shared identity for charts and markers. Prefer a geocoded occurrence.
List<VisitedCity> groupCities(Iterable<Item> items) {
  final cities = <String, VisitedCity>{};
  for (final item in items) {
    for (final place in item.places) {
      final key = place.cityKey;
      if (key == null ||
          place.cityId!.trim().isEmpty ||
          place.aliases.length < 2) {
        continue;
      }
      final existing = cities[key];
      if (existing == null ||
          (!existing.destination.hasCoordinates && place.hasCoordinates)) {
        cities[key] = VisitedCity(place)
          ..trips.addAll(existing?.trips ?? const <Item>[]);
      }
      final trips = cities[key]!.trips;
      if (trips.isEmpty || trips.last.id != item.id) trips.add(item);
    }
  }
  return cities.values.toList()
    ..sort((a, b) => a.destination.cityName.compareTo(b.destination.cityName));
}

bool canManageTripPhotos(Item item, DateTime today) =>
    isVisitedTrip(item, today);

bool canReviewTrip(Item item, DateTime today) => isVisitedTrip(item, today);
bool canCreateMemory(Item item, DateTime today) =>
    !item.deleted && tripStatus(item, today) == TripStatus.past;

String reviewRestriction(Item item, DateTime today) =>
    tripStatus(item, today) == TripStatus.upcoming
    ? '여행을 시작하면 후기를 쓸 수 있어요.'
    : '올바른 여행 날짜를 입력하면 후기 작성 가능 여부를 확인할 수 있어요.';
const memoryRestriction = '여행이 종료된 후 추억 카드를 만들 수 있어요.';
