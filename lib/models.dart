import 'dart:typed_data';
import 'destinations.dart';

const maxTripPhotos = 10;

// 여행 데이터 — 구조화된 필드와 기존 subtitle 데이터를 함께 지원한다.
// 형식이 틀린 항목은 null을 돌려준다 → 목록에서 빠질 뿐 앱이 멈추지 않는다 (Dart 3 패턴 매칭).
//
// TripRecord가 사진과 계획, 여행 기록을 함께 직렬화한다.
typedef TripChange = Future<Item> Function(Item item);
Future<Item> previewTripChange(Item item) async => item;

class Item {
  const Item({
    required this.id,
    required this.title,
    required String subtitle,
    required this.image,
    this.tags = const [],
    this.review = '',
    this.photos = const [],
    this.selectedPlace,
    this.stops = const [],
    this.destination = '',
    this.countryCode = '',
    this.startDate = '',
    this.endDate = '',
    this.favorite = false,
    this.deleted = false,
  }) : _subtitle = subtitle;

  final int id;
  final String title;
  final String _subtitle;
  final DestinationInfo? selectedPlace;
  final List<DestinationInfo> stops;
  Iterable<DestinationInfo> get places => [?destinationInfo, ...stops];
  final String destination;
  final String countryCode;
  final String startDate;
  final String endDate;
  final bool favorite;
  final bool deleted;
  final String review;
  // TripRecord encodes user images separately from legacy metadata.
  final List<Uint8List> photos;

  String get subtitle => startDate.isNotEmpty && endDate.isNotEmpty
      ? '${startDate.replaceAll('-', '.')} – ${endDate.replaceAll('-', '.')} · $destination'
      : _subtitle;

  // Legacy records may store the destination only after the subtitle separator.
  String get destinationName => destination.trim().isNotEmpty
      ? destination.trim()
      : (_subtitle.contains('·') ? _subtitle.split('·').last.trim() : '');
  DestinationInfo? get destinationInfo =>
      selectedPlace ?? resolveDestination(destinationName);
  String get inferredCountryCode => destinationInfo?.countryCode ?? '';
  String get photoUrl => destinationInfo?.photoUrl ?? defaultTripPhoto;

  // 예전 자동 제목만 줄인다. 저장된 제목과 검색용 지명은 그대로 둔다.
  String get displayTitle {
    final place = selectedPlace;
    if (place == null || title != '$destination 여행') return title;
    return '${place.cityName} 여행';
  }

  String get displayLocation {
    final place = selectedPlace;
    if (place == null) return destinationName;
    return {
      place.cityName,
      place.countryName,
    }.where((v) => v.isNotEmpty).join(' · ');
  }

  String get compactDates {
    if (startDate.isEmpty || endDate.isEmpty) {
      return subtitle.split('·').first.trim();
    }
    final start = startDate.replaceAll('-', '.');
    final end = endDate.replaceAll('-', '.');
    if (start == end) return start;
    final sameYear =
        start.length == 10 &&
        end.length == 10 &&
        start.substring(0, 4) == end.substring(0, 4);
    return '$start – ${sameYear ? end.substring(5) : end}';
  }

  String get displayCaption => [
    compactDates,
    displayLocation,
  ].where((v) => v.isNotEmpty).toSet().join(' · ');

  Item copyWith({
    int? id,
    List<String>? tags,
    String? review,
    List<Uint8List>? photos,
    String? title,
    DestinationInfo? selectedPlace,
    List<DestinationInfo>? stops,
    String? destination,
    String? countryCode,
    String? image,
    String? startDate,
    String? endDate,
    bool? favorite,
    bool? deleted,
  }) => Item(
    id: id ?? this.id,
    stops: stops ?? this.stops,
    title: title ?? this.title,
    subtitle: _subtitle,
    image: image ?? this.image,
    tags: tags ?? this.tags,
    review: review ?? this.review,
    photos: photos == null
        ? this.photos
        : List.unmodifiable(photos.take(maxTripPhotos)),
    selectedPlace:
        selectedPlace ??
        (destination == null || destination == this.destination
            ? this.selectedPlace
            : null),
    destination: destination ?? this.destination,
    countryCode: countryCode ?? this.countryCode,
    startDate: startDate ?? this.startDate,
    endDate: endDate ?? this.endDate,
    favorite: favorite ?? this.favorite,
    deleted: deleted ?? this.deleted,
  );

  Map<String, Object> toJson({bool includeId = true}) => {
    if (includeId) 'id': id,
    'title': title,
    'subtitle': subtitle,
    'image': photoUrl,
    'tags': tags,
    'review': review,
    'destination': destination,
    'countryCode': inferredCountryCode,
    'startDate': startDate,
    'endDate': endDate,
    'favorite': favorite,
    'deleted': deleted,
  };
  final String image;
  final List<String> tags;

  /// Dart 3 패턴 예: 맵 모양이 맞으면 꺼내고(구조 분해), 아니면 null.
  static Item? fromJson(Object? json) {
    return switch (json) {
      {
        'id': int id,
        'title': String title,
        'subtitle': String subtitle,
        'image': String image,
      } =>
        Item(
          id: id,
          title: title,
          subtitle: subtitle,
          image: image,
          // 있어도 되고 없어도 되는 필드: 모양이 다르면 빈 목록
          destination: json['destination'] is String
              ? json['destination'] as String
              : '',
          countryCode: json['countryCode'] is String
              ? (json['countryCode'] as String).trim().toUpperCase()
              : '',
          startDate: json['startDate'] is String
              ? json['startDate'] as String
              : '',
          endDate: json['endDate'] is String ? json['endDate'] as String : '',
          review: json['review'] is String ? json['review'] as String : '',
          favorite: json['favorite'] == true,
          deleted: json['deleted'] == true,
          tags: switch (json['tags']) {
            List<Object?> t => t.whereType<String>().toList(),
            _ => const [],
          },
        ),
      _ => null,
    };
  }
}

class Note {
  const Note({
    required this.id,
    required this.itemId,
    required this.text,
    required this.date,
    this.time = '',
    this.photo,
  });
  final int id;
  final int itemId;
  final String text;
  final String date;
  final String time;
  // A note owns one image independently of the trip gallery.
  final Uint8List? photo;
  Note copyWith({String? text, Uint8List? photo, bool clearPhoto = false}) =>
      Note(
        id: id,
        itemId: itemId,
        text: text ?? this.text,
        date: date,
        time: time,
        photo: clearPhoto ? null : photo ?? this.photo,
      );
  static Note? fromJson(Object? json) => switch (json) {
    {
      'id': int id,
      'itemId': int itemId,
      'text': String text,
      'date': String date,
    } =>
      Note(
        id: id,
        itemId: itemId,
        text: text,
        date: date,
        time:
            json['time'] is String &&
                RegExp(
                  r'^(?:[01]\d|2[0-3]):[0-5]\d$',
                ).hasMatch(json['time'] as String)
            ? json['time'] as String
            : '',
      ),
    _ => null,
  };
}

// ISO 3166-1 alpha-2 codes; country identity never comes from tags or city names.
const validCountryCodes = <String>{
  'AD',
  'AE',
  'AF',
  'AG',
  'AI',
  'AL',
  'AM',
  'AO',
  'AQ',
  'AR',
  'AS',
  'AT',
  'AU',
  'AW',
  'AX',
  'AZ',
  'BA',
  'BB',
  'BD',
  'BE',
  'BF',
  'BG',
  'BH',
  'BI',
  'BJ',
  'BL',
  'BM',
  'BN',
  'BO',
  'BQ',
  'BR',
  'BS',
  'BT',
  'BV',
  'BW',
  'BY',
  'BZ',
  'CA',
  'CC',
  'CD',
  'CF',
  'CG',
  'CH',
  'CI',
  'CK',
  'CL',
  'CM',
  'CN',
  'CO',
  'CR',
  'CU',
  'CV',
  'CW',
  'CX',
  'CY',
  'CZ',
  'DE',
  'DJ',
  'DK',
  'DM',
  'DO',
  'DZ',
  'EC',
  'EE',
  'EG',
  'EH',
  'ER',
  'ES',
  'ET',
  'FI',
  'FJ',
  'FK',
  'FM',
  'FO',
  'FR',
  'GA',
  'GB',
  'GD',
  'GE',
  'GF',
  'GG',
  'GH',
  'GI',
  'GL',
  'GM',
  'GN',
  'GP',
  'GQ',
  'GR',
  'GS',
  'GT',
  'GU',
  'GW',
  'GY',
  'HK',
  'HM',
  'HN',
  'HR',
  'HT',
  'HU',
  'ID',
  'IE',
  'IL',
  'IM',
  'IN',
  'IO',
  'IQ',
  'IR',
  'IS',
  'IT',
  'JE',
  'JM',
  'JO',
  'JP',
  'KE',
  'KG',
  'KH',
  'KI',
  'KM',
  'KN',
  'KP',
  'KR',
  'KW',
  'KY',
  'KZ',
  'LA',
  'LB',
  'LC',
  'LI',
  'LK',
  'LR',
  'LS',
  'LT',
  'LU',
  'LV',
  'LY',
  'MA',
  'MC',
  'MD',
  'ME',
  'MF',
  'MG',
  'MH',
  'MK',
  'ML',
  'MM',
  'MN',
  'MO',
  'MP',
  'MQ',
  'MR',
  'MS',
  'MT',
  'MU',
  'MV',
  'MW',
  'MX',
  'MY',
  'MZ',
  'NA',
  'NC',
  'NE',
  'NF',
  'NG',
  'NI',
  'NL',
  'NO',
  'NP',
  'NR',
  'NU',
  'NZ',
  'OM',
  'PA',
  'PE',
  'PF',
  'PG',
  'PH',
  'PK',
  'PL',
  'PM',
  'PN',
  'PR',
  'PS',
  'PT',
  'PW',
  'PY',
  'QA',
  'RE',
  'RO',
  'RS',
  'RU',
  'RW',
  'SA',
  'SB',
  'SC',
  'SD',
  'SE',
  'SG',
  'SH',
  'SI',
  'SJ',
  'SK',
  'SL',
  'SM',
  'SN',
  'SO',
  'SR',
  'SS',
  'ST',
  'SV',
  'SX',
  'SY',
  'SZ',
  'TC',
  'TD',
  'TF',
  'TG',
  'TH',
  'TJ',
  'TK',
  'TL',
  'TM',
  'TN',
  'TO',
  'TR',
  'TT',
  'TV',
  'TW',
  'TZ',
  'UA',
  'UG',
  'UM',
  'US',
  'UY',
  'UZ',
  'VA',
  'VC',
  'VE',
  'VG',
  'VI',
  'VN',
  'VU',
  'WF',
  'WS',
  'YE',
  'YT',
  'ZA',
  'ZM',
  'ZW',
};
