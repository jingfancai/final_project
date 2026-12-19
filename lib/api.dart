import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'destinations.dart';
import 'models.dart';
import 'weather.dart';
import 'trip_record.dart';

const _apiBaseOverride = String.fromEnvironment('API_BASE');

/// json-server 주소. API_BASE를 넘기면 그 값, 아니면 실행 대상에 맞는 기본값.
String get apiBase {
  if (_apiBaseOverride.isNotEmpty) return _apiBaseOverride;
  // Android 에뮬레이터 안의 localhost는 에뮬레이터 자신 → PC는 10.0.2.2
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    return 'http://10.0.2.2:3000';
  }
  return 'http://localhost:3000';
}

/// loading(=slow) · error · empty — 그 외 값이면 평소처럼 서버에서 가져온다.
const demoState = String.fromEnvironment('DEMO_STATE');

/// 화면에 그대로 보여 줄 수 있는 오류 문장
class ApiException implements Exception {
  const ApiException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// All HTTP operations live here. Pass a client for protocol-level tests.
class TripApi {
  TripApi({http.Client? client, String? base})
    : _client = client ?? http.Client(),
      _base = (base ?? apiBase).trim().replaceFirst(RegExp(r'/+$'), '');

  final http.Client _client;
  final String _base;

  Future<http.Response> _get(String path) async {
    try {
      final response = await _client
          .get(Uri.parse('$_base/$path'))
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) {
        throw ApiException('목록을 불러오지 못했어요 (HTTP ${response.statusCode}).');
      }
      return response;
    } on ApiException {
      rethrow;
    } on Exception {
      throw const ApiException('서버에 연결하지 못했어요. 연결을 확인하고 다시 시도해 주세요.');
    }
  }

  Object? _decode(http.Response response) {
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw const ApiException('서버 응답 형식이 올바르지 않아요.');
    }
  }

  Future<List<Object?>> _list(String path) async {
    final data = _decode(await _get(path));
    if (data is! List) throw const ApiException('서버가 목록을 반환하지 않았어요.');
    return data;
  }

  TripRecord _record(Object? raw) {
    try {
      return TripRecord.decode(raw);
    } catch (_) {
      throw const ApiException('여행 데이터 형식이 올바르지 않아요.');
    }
  }

  int skippedRecords = 0;
  Future<List<TripRecord>> records() async {
    final rows = await _list('items');
    final records = <TripRecord>[];
    final seen = <int>{};
    final duplicates = <int>{};
    for (final row in rows) {
      try {
        final record = _record(row);
        if (!seen.add(record.item.id)) duplicates.add(record.item.id);
        records.add(record);
      } on ApiException {
        // Never overwrite a broken record with a partially decoded trip.
        continue;
      }
    }
    records.removeWhere((r) => duplicates.contains(r.item.id));
    if (rows.isNotEmpty && records.isEmpty) {
      throw const ApiException('여행 데이터 형식이 올바르지 않아요.');
    }
    skippedRecords = rows.length - records.length;
    return records;
  }

  Future<TripRecord> write(TripRecord record, {bool create = false}) async {
    final id = record.item.id;
    final deleting = record.item.deleted;
    final uri = Uri.parse(
      create ? '$_base/items' : '$_base/items/$id?revision=${record.revision}',
    );
    const headers = {'Content-Type': 'application/json; charset=utf-8'};
    try {
      final body = deleting ? null : utf8.encode(jsonEncode(record.encode()));
      if (body != null && body.length > 48 * 1024 * 1024) {
        throw const ApiException('사진 용량이 커요. 사진 크기나 수를 줄여 주세요.');
      }
      final response =
          await (deleting
                  ? _client.delete(uri)
                  : create
                  ? _client.post(uri, headers: headers, body: body)
                  : _client.put(uri, headers: headers, body: body))
              .timeout(const Duration(seconds: 20));
      if (response.statusCode == 409) {
        throw const ApiException('이미 저장되었거나 변경된 여행이에요. 새로고침해 주세요.');
      }
      if (response.statusCode != (create ? 201 : 200)) {
        throw ApiException('여행 변경에 실패했어요 (HTTP ${response.statusCode}).');
      }
      final raw = _decode(response);
      if (deleting && raw is Map && raw.isEmpty) return record;
      if (deleting) throw const ApiException('삭제 결과를 확인할 수 없어요.');
      final saved = _record(raw);
      if (saved.item.id != id ||
          saved.revision != (create ? 0 : record.revision + 1) ||
          jsonEncode(saved.encode()) != jsonEncode(record.encode())) {
        throw const ApiException('저장 결과가 달라요. 새로고침해 주세요.');
      }
      return saved;
    } on ApiException {
      rethrow;
    } on Exception {
      throw const ApiException('저장 결과를 확인하지 못했어요. 연결 후 새로고침해 주세요.');
    }
  }

  void close() => _client.close();

  Future<List<Item>> load() async =>
      (await records()).map((r) => r.item).toList();

  Future<List<Note>> notes(int itemId) async => (await _list(
    'notes?itemId=$itemId',
  )).map(Note.fromJson).nonNulls.toList();
}

final _api = TripApi();
Future<List<Item>> fetchItems() async {
  if (demoState == 'error') throw const ApiException('DEMO_STATE=error');
  if (demoState == 'empty') return [];
  if (demoState == 'loading' || demoState == 'slow') {
    await Future<void>.delayed(const Duration(seconds: 3));
  }
  return _api.load();
}

Future<List<Note>> fetchNotes(int itemId) => _api.notes(itemId);

/// 화면이 데이터를 받는 함수 모양 — 테스트에서는 가짜 함수를 넣는다.
typedef ItemsLoader = Future<List<Item>> Function();
typedef NotesLoader = Future<List<Note>> Function(int itemId);

typedef PlaceLookup = Future<List<DestinationInfo>> Function(String);

/// Open-Meteo uses GeoNames IDs. A name alone cannot identify a city.
Future<List<DestinationInfo>> geocode(
  String query, {
  http.Client? client,
  bool english = false,
}) async {
  final uri = Uri.https('geocoding-api.open-meteo.com', '/v1/search', {
    'name': query.trim(),
    'language': english ? 'en' : 'ko',
    'count': '20',
    'format': 'json',
  });
  final response = await (client == null ? http.get(uri) : client.get(uri))
      .timeout(const Duration(seconds: 8));
  if (response.statusCode != 200) {
    throw ApiException('여행지 검색 실패 (HTTP ${response.statusCode})');
  }
  final body = jsonDecode(utf8.decode(response.bodyBytes));
  if (body is! Map || body['error'] == true) {
    throw const FormatException('Invalid search response');
  }
  // Open-Meteo omits results when no place matches.
  if (!body.containsKey('results') && body['generationtime_ms'] is num) {
    return [];
  }
  final rows = body['results'];
  if (rows is! List) throw const FormatException('Invalid results');
  final places = <int, DestinationInfo>{};
  for (final row in rows) {
    if (row is! Map) throw const FormatException('Invalid place');
    final feature = row['feature_code'];
    final countryOnly = feature is String && feature.startsWith('PCL');
    if (feature is String && !countryOnly && !feature.startsWith('PPL')) {
      continue;
    }
    final id = row['id'];
    final name = row['name'];
    final country = row['country'];
    final code = row['country_code'];
    final lat = row['latitude'];
    final lon = row['longitude'];
    if (id is! int ||
        name is! String ||
        name.trim().isEmpty ||
        country is! String ||
        country.trim().isEmpty ||
        code is! String ||
        !RegExp(r'^[A-Z]{2}$').hasMatch(code) ||
        lat is! num ||
        !lat.isFinite ||
        lat.abs() > 90 ||
        lon is! num ||
        !lon.isFinite ||
        lon.abs() > 180) {
      throw const FormatException('Invalid location');
    }
    // Keep the catalog identity and photo only for a nearby exact match.
    final local = resolveDestination(name);
    final canonical =
        !countryOnly &&
            local != null &&
            local.cityId != null &&
            local.countryCode == code &&
            local.hasCoordinates &&
            (lat - local.latitude!).abs() < 0.05 &&
            (lon - local.longitude!).abs() < 0.05
        ? local
        : null;
    places[id] = DestinationInfo(
      code,
      country,
      [name, name],
      photoUrl: canonical?.photoUrl ?? defaultTripPhoto,
      cityId: countryOnly ? null : canonical?.cityId ?? 'geonames-$id',
      latitude: lat.toDouble(),
      longitude: lon.toDouble(),
      region: [
        row['admin1'],
        row['admin2'],
      ].whereType<String>().toSet().join(', '),
      geoId: id,
    );
  }
  return places.values.toList();
}

typedef WeatherPoint = ({double lat, double lon});

/// One request per coordinate pair, including concurrent editor/detail cards.
class WeatherService {
  WeatherService({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;
  final _pending = <WeatherPoint, Future<Weather?>>{};
  final _cache = <WeatherPoint, ({DateTime at, Weather value})>{};

  Future<Weather?> load(WeatherPoint point, {bool refresh = false}) {
    if (!point.lat.isFinite ||
        !point.lon.isFinite ||
        point.lat.abs() > 90 ||
        point.lon.abs() > 180) {
      return Future.error(const ApiException('좌표를 확인해 주세요.'));
    }
    final active = _pending[point];
    if (active != null) return active;
    final now = DateTime.now();
    _cache.removeWhere(
      (_, entry) => now.difference(entry.at) >= const Duration(minutes: 5),
    );
    if (refresh) _cache.remove(point);
    final hit = _cache[point];
    if (hit != null) return Future.value(hit.value);
    return _pending[point] = _fetch(point).whenComplete(() {
      _pending.remove(point);
    });
  }

  Future<Weather?> _fetch(WeatherPoint point) async {
    final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': point.lat.toString(),
      'longitude': point.lon.toString(),
      'current':
          'temperature_2m,apparent_temperature,weather_code,relative_humidity_2m,wind_speed_10m',
      'daily': 'temperature_2m_max,temperature_2m_min,weather_code',
      'forecast_days': '${Weather.maxForecastDays + 1}',
      'timezone': 'auto',
      'wind_speed_unit': 'kmh',
      'temperature_unit': 'celsius',
    });
    final response = await _client.get(uri).timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) {
      throw ApiException('날씨 요청 실패 (HTTP ${response.statusCode})');
    }
    final value = Weather.parse(jsonDecode(utf8.decode(response.bodyBytes)));
    if (value != null) {
      if (_cache.length >= 32) _cache.remove(_cache.keys.first);
      _cache[point] = (at: DateTime.now(), value: value);
    }
    return value;
  }

  void dispose() => _client.close();
}
