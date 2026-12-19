import 'dart:async';
import 'package:flutter/foundation.dart';
import 'api.dart';
import 'destinations.dart';

class DestinationSearch extends ChangeNotifier {
  DestinationSearch({this.lookup = geocode});
  final PlaceLookup lookup;
  Timer? _timer;
  int _generation = 0;
  String query = '';
  String theme = '전체';
  bool english = false;

  void changeOrder(bool useEnglish) {
    if (english == useEnglish) return;
    english = useEnglish;
    if (query.isNotEmpty && theme == '전체' && lookup == geocode) {
      update(query, theme);
    } else {
      notifyListeners();
    }
  }

  Future<List<DestinationInfo>> _search(String name) =>
      english && lookup == geocode
      ? geocode(name, english: true)
      : lookup(name);

  bool loading = false;
  bool failed = false;
  String? validation;
  List<DestinationInfo> local = searchDestinations();
  List<DestinationInfo> remote = [];

  void update(String input, String filter) {
    _timer?.cancel();
    final generation = ++_generation;
    query = input.trim();
    theme = filter;
    remote = [];
    failed = false;
    validation = null;
    final length = query.runes.length;
    if (input.isNotEmpty &&
        (length == 0 ||
            length > 80 ||
            !RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(query))) {
      validation = '도시나 국가 이름을 80자 이내로 입력해 주세요.';
    } else if (length == 1 && theme == '전체') {
      validation = '세계 검색은 두 글자부터 가능해요.';
    }
    local = searchDestinations(
      query: query,
      theme: theme == '전체' ? null : theme,
    );
    loading = validation == null && query.isNotEmpty && theme == '전체';
    if (loading) {
      _timer = Timer(const Duration(milliseconds: 400), () => _run(generation));
    }
    notifyListeners();
  }

  Future<void> _run(int generation) async {
    try {
      final input = query;
      var matches = await _search(input);
      if (generation != _generation) return;
      if (matches.isEmpty) {
        final alternate = _alternateName(input);
        if (alternate != null) {
          matches = await _search(alternate);
        }
      }
      if (generation != _generation) return;
      remote = matches;
      final keys = matches.map((place) => place.cityKey).nonNulls.toSet();
      local = local.where((place) => !keys.contains(place.cityKey)).toList();
    } on Exception {
      if (generation != _generation) return;
      failed = true;
    }
    loading = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _generation++;
    _timer?.cancel();
    super.dispose();
  }
}

// Retry only with a known spelling. Coordinates always come from the service.
String? _alternateName(String input) {
  final name = input.endsWith('市') && input.length > 2
      ? input.substring(0, input.length - 1)
      : input;
  const aliases = {'青岛': 'Qingdao', '青島': 'Qingdao', '칭다오': 'Qingdao'};
  final english = aliases[name] ?? resolveDestination(name)?.aliases.first;
  if (english != null && english.toLowerCase() != input.toLowerCase()) {
    return english;
  }
  return name == input ? null : name;
}
