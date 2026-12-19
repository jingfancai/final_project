import 'package:flutter/foundation.dart';
import 'api.dart';
import 'models.dart';
import 'trip_record.dart';
import 'trip_plans.dart';
import 'trip_statistics.dart';

class TripStore extends ChangeNotifier {
  TripStore(TripApi api) : _api = api, _preview = null;
  TripStore.preview(ItemsLoader loader) : _preview = loader, _api = null;
  final TripApi? _api;
  final ItemsLoader? _preview;
  bool get persistent => _api != null;
  Map<int, TripRecord> _rows = {};
  List<Item> get items => [for (final r in _rows.values) r.item];
  TripRecord record(int id) =>
      _rows[id] ?? (throw const ApiException('여행을 찾을 수 없어요.'));
  TripHistory? _history;
  int skippedRecords = 0;
  // All tabs share the home calendar timer, even while home is offstage.
  void refreshCalendar() {
    _history = null;
    _emit();
  }

  TripHistory get history {
    final today = DateTime.now();
    final cached = _history;
    if (cached != null &&
        cached.day == DateTime.utc(today.year, today.month, today.day)) {
      return cached;
    }
    final history = TripHistory(items, today);
    _history = history;
    return history;
  }

  bool loading = false, saving = false;
  Object? loadError, writeError;
  int _next = -1;
  bool _disposed = false;
  void _emit() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _api?.close();
    super.dispose();
  }

  Future<void> reload() async {
    if (loading || saving) return;
    loading = true;
    loadError = null;
    _emit();
    try {
      final api = _api;
      if (api != null && demoState == 'error') {
        throw const ApiException('DEMO_STATE=error');
      }
      if (api != null && ['loading', 'slow'].contains(demoState)) {
        await Future<void>.delayed(const Duration(seconds: 3));
      }
      final rows = api == null
          ? (await _preview!()).map((item) => TripRecord(item))
          : demoState == 'empty'
          ? <TripRecord>[]
          : await api.records();
      _history = null;
      skippedRecords = api?.skippedRecords ?? 0;
      _rows = {
        for (final r in rows)
          if (!r.item.deleted) r.item.id: r,
      };
    } catch (e) {
      loadError = e;
    } finally {
      loading = false;
      _emit();
    }
  }

  Future<Item> save(
    Item item, {
    bool create = false,
    TripRecord? restore,
    List<TravelPlan>? plans,
    List<Note>? notes,
  }) async {
    if (loading || saving) {
      throw const ApiException('처리 중이에요. 잠시 후 다시 시도해 주세요.');
    }
    if (create && restore == null && !persistent) {
      while (_rows.containsKey(_next)) {
        _next--;
      }
      item = item.copyWith(id: _next--);
    }
    if (create && _rows.containsKey(item.id)) {
      throw const ApiException('이미 등록된 여행이에요.');
    }
    final old = create ? restore : record(item.id);
    if (old != null &&
        !item.deleted &&
        (old.item.startDate != item.startDate ||
            old.item.endDate != item.endDate) &&
        old.plans.any((p) => validateTravelPlan(p, item) != null)) {
      throw const ApiException('기존 계획이 여행 기간을 벗어나요. 계획 날짜를 먼저 조정해 주세요.');
    }
    final draft = TripRecord(
      item,
      revision: old?.revision ?? 0,
      plans: plans == null
          ? old?.plans ?? const []
          : List.unmodifiable(sortedTravelPlans(plans)),
      notes: notes == null ? old?.notes ?? const [] : List.unmodifiable(notes),
    );
    saving = true;
    writeError = null;
    _emit();
    try {
      final saved = _api == null
          ? draft
          : await _api.write(draft, create: create);
      _history = null;
      if (item.deleted) {
        _rows.remove(item.id);
      } else {
        _rows[item.id] = TripRecord(
          saved.item,
          revision: saved.revision,
          plans: draft.plans,
          notes: draft.notes,
        );
      }
      return saved.item;
    } catch (e) {
      writeError = e;
      rethrow;
    } finally {
      saving = false;
      _emit();
    }
  }
}
