import 'dart:convert';
import 'dart:typed_data';
import 'destinations.dart';
import 'models.dart';
import 'trip_plans.dart';
import 'trip_insights.dart';

/// The server stores one complete trip, so undo also restores its attachments.
class TripRecord {
  const TripRecord(
    this.item, {
    this.plans = const [],
    this.notes = const [],
    this.revision = 0,
  });
  final Item item;
  final List<TravelPlan> plans;
  final List<Note> notes;
  final int revision;

  static Map<String, Object?> _placeJson(DestinationInfo place) => {
    'countryCode': place.countryCode,
    'countryName': place.countryName,
    'aliases': place.aliases,
    'cityId': place.cityId,
    'geoId': place.geoId,
    'region': place.region,
    'latitude': place.latitude,
    'longitude': place.longitude,
    'photoUrl': place.photoUrl,
  };

  Map<String, Object?> encode() {
    final place = item.destinationInfo;
    return {
      ...item.toJson(),
      if (place == null && item.countryCode.isNotEmpty)
        'countryCode': item.countryCode,
      if (place != null) 'place': _placeJson(place),
      if (item.stops.isNotEmpty) 'stops': item.stops.map(_placeJson).toList(),
      'photos': item.photos.map(base64Encode).toList(),
      'plans': [
        for (final p in plans)
          {
            'date': p.date,
            'time': p.time,
            'place': p.place,
            'activity': p.activity,
            'completed': p.completed,
          },
      ],
      'notes': [
        for (final n in notes)
          {
            'id': n.id,
            'itemId': item.id,
            'date': n.date,
            'time': n.time,
            'text': n.text,
            if (n.photo != null) 'photo': base64Encode(n.photo!),
          },
      ],
    };
  }

  factory TripRecord.decode(Object? raw) {
    const invalid = FormatException('trip');
    if (raw is! Map<String, dynamic>) throw invalid;
    for (final key in [
      'startDate',
      'endDate',
      'destination',
      'review',
      'countryCode',
    ]) {
      if (raw.containsKey(key) && raw[key] is! String) throw invalid;
    }
    if (raw.containsKey('tags') &&
        (raw['tags'] is! List ||
            (raw['tags'] as List).any((t) => t is! String))) {
      throw invalid;
    }
    final item = Item.fromJson(raw);
    if (item == null ||
        item.title.trim().isEmpty ||
        (raw.containsKey('favorite') && raw['favorite'] is! bool) ||
        ((item.startDate.isNotEmpty || item.endDate.isNotEmpty) &&
            TripDates.fromItem(item) == null)) {
      throw invalid;
    }
    DestinationInfo readPlace(dynamic p) {
      final aliases = List<String>.from(p['aliases'] as List);
      final lat = (p['latitude'] as num?)?.toDouble();
      final lon = (p['longitude'] as num?)?.toDouble();
      if (aliases.length < 2 ||
          aliases[1].trim().isEmpty ||
          (lat != null && (!lat.isFinite || lat.abs() > 90)) ||
          (lon != null && (!lon.isFinite || lon.abs() > 180))) {
        throw invalid;
      }
      return DestinationInfo(
        p['countryCode'] as String,
        p['countryName'] as String,
        aliases,
        photoUrl: p['photoUrl'] as String? ?? defaultTripPhoto,
        cityId: p['cityId'] as String?,
        geoId: p['geoId'] as int?,
        region: p['region'] as String? ?? '',
        latitude: lon == null ? null : lat,
        longitude: lat == null ? null : lon,
      );
    }

    final place = raw['place'] == null ? null : readPlace(raw['place']);
    final stops = (raw['stops'] as List? ?? []).map(readPlace).toList();
    Uint8List photo(Object? data) {
      final bytes = base64Decode(data as String);
      if (bytes.isEmpty) throw invalid;
      return bytes;
    }

    final photos = (raw['photos'] as List? ?? []).map(photo).toList();
    if (photos.length > maxTripPhotos) throw invalid;
    final notes = <Note>[];
    for (final n in raw['notes'] as List? ?? []) {
      final note = Note.fromJson(n);
      if (note == null ||
          note.itemId != item.id ||
          note.text.trim().isEmpty ||
          notes.any((n) => n.id == note.id)) {
        throw invalid;
      }
      notes.add(
        n['photo'] == null ? note : note.copyWith(photo: photo(n['photo'])),
      );
    }
    final plans = <TravelPlan>[];
    for (final plan in raw['plans'] as List? ?? []) {
      final time = plan['time'] as String;
      if (!RegExp(r'^(?:[01]\d|2[0-3]):[0-5]\d$').hasMatch(time)) throw invalid;
      plans.add(
        TravelPlan(
          date: plan['date'] as String,
          time: time,
          place: plan['place'] as String,
          activity: plan['activity'] as String,
          completed: plan['completed'] as bool,
        ),
      );
    }
    if (plans.any((plan) => validateTravelPlan(plan, item) != null)) {
      throw invalid;
    }
    return TripRecord(
      item.copyWith(
        selectedPlace: place,
        stops: List.unmodifiable(stops),
        photos: photos,
      ),
      notes: List.unmodifiable(notes),
      plans: List.unmodifiable(plans),
      revision: raw['revision'] as int? ?? 0,
    );
  }
}
