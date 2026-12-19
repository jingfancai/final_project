// 화면 A — 나의 여행 목록 · 디자인 가이드 대응표
// A-1 SliverAppBar + IconButton · 여행 제목과 화면 설정 · P04
// A-2 JournalCover + PhotoCaption · 여행 카드 목록 · P02 · P06
// A-3 LayoutBuilder + Wrap · 지난 여행 사진 격자 · P07 · P08
// A-4 LoadingView · 불러오는 중 표시 · P01
// A-5 ErrorView + FilledButton · 오류 안내·다시 시도 · P09
// A-6 EmptyView · 빈 목록 안내 · P01
// A-7 TextField · 여행 검색 · P07
// A-8 FilterChip + DropdownButton · 즐겨찾기 필터·그룹 내 정렬 · P07
// A-9 IconButton + AlertDialog + SnackBar · 즐겨찾기·삭제·실행 취소 · P03 · P05
// A-10 Wrap + Chip · 전체 여행 통계 · P01 · P10
// A-11 TripEditor · 여행 추가 · P05
// A-13 AppShell + IndexedStack · 여행 도구 모음 · P04 · P07
// A-12 IconButton · 여행 새로고침 · P09
import 'dart:async';
import 'package:flutter/material.dart';
import '../api.dart';
import '../app_shell.dart';
import '../design.dart';
import '../editorial.dart';
import 'package:flutter/services.dart';
import '../models.dart';
import '../widgets.dart';
import '../trip_insights.dart';
import '../trip_editor.dart';
import 'package:provider/provider.dart';
import '../trip_store.dart';
import '../trip_record.dart';
import 'b_detail_screen.dart';
import 'footprints.dart';
import 'c_result_sheet.dart';
import 'e_recommendations_dialog.dart';

const wideBreakpoint = 600.0;

class ListScreen extends StatefulWidget {
  const ListScreen({
    super.key,
    this.withNavigation = false,
    this.load = fetchItems,
    this.loadNotes = fetchNotes,
    this.lookup = geocode,
  });

  final bool withNavigation;
  final ItemsLoader load;
  final NotesLoader loadNotes;
  final PlaceLookup lookup;

  @override
  State<ListScreen> createState() => _ListScreenState();
}

class _ListScreenState extends State<ListScreen> {
  late final TripStore _store;
  late final Timer _dayCheck;
  late final bool _ownsStore;
  List<Item> get _items => _store.items;
  @override
  void initState() {
    super.initState();
    final shared = context.read<TripStore?>();
    _ownsStore = shared == null;
    _store = shared ?? TripStore.preview(widget.load);
    if (_ownsStore) _store.reload();
    var day = DateUtils.dateOnly(DateTime.now());
    _dayCheck = Timer.periodic(const Duration(minutes: 1), (_) {
      final today = DateUtils.dateOnly(DateTime.now());
      if (day != today) {
        day = today;
        _store.refreshCalendar();
      }
    });
  }

  final _searchController = TextEditingController();
  String _query = '';
  bool _favoritesOnly = false;
  TripSort _sort = TripSort.newest;
  bool _hadDeletion = false;
  final Set<int> _busyIds = {};
  Set<int> get _favorites =>
      _items.where((item) => item.favorite).map((item) => item.id).toSet();

  @override
  void dispose() {
    _dayCheck.cancel();
    if (_ownsStore) _store.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<Item> _change(Item item) => _store.save(item);

  Future<bool> _action(Item item, {TripRecord? restore}) async {
    if (_busyIds.contains(item.id)) return false;
    setState(() => _busyIds.add(item.id));
    try {
      await _store.save(item, create: restore != null, restore: restore);
      return true;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$error')));
      }
      return false;
    } finally {
      if (mounted) setState(() => _busyIds.remove(item.id));
    }
  }

  Future<void> _toggleFavorite(Item item) async {
    // STATE: 저장 확인 후 목록과 통계를 함께 갱신한다.
    if (await _action(item.copyWith(favorite: !item.favorite))) {
      HapticFeedback.selectionClick();
    }
  }

  Future<bool?> _confirmDelete(Item item) => showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      // A-9 P05
      title: const Text('여행 삭제'),
      content: Text(
        '“${item.title}” 여행을 삭제할까요?\n계획, 기록과 사진도 함께 삭제돼요. 실행 취소할 수 있어요.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('취소'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('삭제'),
        ),
      ],
    ),
  );
  Future<void> _deleteTrip(Item item, {bool confirmed = false}) async {
    if (!confirmed && await _confirmDelete(item) != true) return;
    if (!mounted) return;
    if (_store.loading || !_items.any((row) => row.id == item.id)) return;
    final backup = _store.record(item.id);
    if (!await _action(item.copyWith(deleted: true)) || !mounted) return;
    setState(() => _hadDeletion = true);
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        // Action snack bars persist by default in this Flutter version.
        persist: false,
        duration: MediaQuery.accessibleNavigationOf(context)
            ? const Duration(seconds: 10)
            : const Duration(seconds: 4),
        content: Text('${item.title} 여행이 삭제되었습니다.'),
        action: SnackBarAction(
          label: '실행 취소',
          onPressed: () async {
            final restored = await _action(item, restore: backup);
            if (!restored && mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: const Text('복원하지 못했어요. 다시 시도해 주세요.'),
                  action: SnackBarAction(
                    label: '다시 시도',
                    onPressed: () => _action(item, restore: backup),
                  ),
                ),
              );
            }
          },
        ),
      ),
    );
  }

  void _resetFilters() {
    _searchController.clear();
    setState(() {
      _query = '';
      _favoritesOnly = false;
    });
  }

  void _retry() {
    ScaffoldMessenger.of(context).clearSnackBars();
    _store.reload();
  }

  Future<void> _open(Item item) async {
    if (_store.loading || !_items.any((row) => row.id == item.id)) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final route = MaterialPageRoute<Item>(
      builder: (context) => DetailScreen(
        item: item,
        save: _change,
        confirmDelete: _confirmDelete,
        loadNotes: _store.persistent
            ? (id) async => _store.record(id).notes
            : widget.loadNotes,
        store: _store,
      ),
    );
    final remove = await Navigator.of(context).push<Item>(route);
    if (remove != null) {
      await route.completed;
      if (mounted) await _deleteTrip(remove, confirmed: true);
    }
  }

  Future<void> _addTrip({TripSuggestion? suggestion}) async {
    final id = DateTime.now().microsecondsSinceEpoch;
    final created = await showDialog<Item>(
      useSafeArea: MediaQuery.sizeOf(context).width >= 600,
      context: context,
      barrierDismissible: false,
      builder: (_) => TripEditor(
        initialTitle: suggestion?.title,
        initialDestination: suggestion?.destination,
        initialPlace: suggestion?.place,
        initialTags: suggestion == null || suggestion.theme.isEmpty
            ? const []
            : [suggestion.theme],
        save: (item) => _store.save(item.copyWith(id: id), create: true),
      ),
    );
    if (mounted && created != null && widget.withNavigation) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('여행을 추가했어요.'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _recommendations() async {
    final suggestion = await showDialog<TripSuggestion>(
      context: context,
      builder: (_) => RecommendationsDialog(lookup: widget.lookup),
    );
    if (suggestion != null && mounted) await _addTrip(suggestion: suggestion);
  }

  Future<void> _recap() async {
    try {
      final items = _items;
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (sheetContext) => ChangeNotifierProvider.value(
          value: _store,
          child: ResultSheet(
            items: items,
            onSelect: (item) {
              Navigator.of(sheetContext).pop();
              _open(item);
            },
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('여행 기록을 불러오지 못했어요.')));
      }
    }
  }

  // A-13 P07: 동일한 버튼 크기와 간격, 좁은 창에서 적응 배치.
  Widget _buildTripHeader() => LayoutBuilder(
    builder: (context, constraints) {
      final style = FilledButton.styleFrom(
        backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
        foregroundColor: Theme.of(context).colorScheme.primary,
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      );
      final recap = FilledButton(
        key: const ValueKey('open-recap'),
        style: style,
        onPressed: _recap,
        child: const Text('기록 모아보기'),
      );
      final recommendations = FilledButton(
        key: const ValueKey('open-recommendations'),
        style: style,
        onPressed: _recommendations,
        child: const Text('여행지 추천'),
      );
      final actions = constraints.maxWidth < 260
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [recap, const SizedBox(height: 8), recommendations],
            )
          : Row(
              children: [
                Expanded(child: recap),
                const SizedBox(width: 8),
                Expanded(child: recommendations),
              ],
            );
      final title = Text(
        '나의 여행',
        style: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w800,
          color: Theme.of(context).colorScheme.onSurface,
        ),
      );
      return constraints.maxWidth >= 560
          ? Row(
              children: [
                title,
                const SizedBox(width: 24),
                Expanded(child: actions),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [title, const SizedBox(height: 12), actions],
            );
    },
  );

  Widget _buildControls(List<Item> items, int resultCount) {
    final summary = _store.history;
    final started = summary.forYear();
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!widget.withNavigation) ...[
            Text(
              '전체 여행 통계',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            Wrap(
              spacing: 8,
              children: [
                // A-10 P01
                Chip(label: Text('총 여행 ${started.trips.length}')),
                if (items.length != started.trips.length)
                  Chip(label: Text('전체 기록 ${items.length}')),
                Chip(label: Text('즐겨찾기 ${_favorites.length}')),
                Chip(label: Text('예정 ${summary.upcoming}')),
                Chip(label: Text('진행 ${summary.ongoing}')),
                Chip(label: Text('완료 ${summary.completed}')),
                if (summary.unknown > 0)
                  Chip(label: Text('날짜 미정 ${summary.unknown}')),
                Chip(label: Text('여행일 합계 ${started.days}일')),
                Chip(label: Text('방문 국가 ${started.ranking.length}개')),
                Chip(label: Text('방문 도시 수 ${started.cityCount}개')),
              ],
            ),
            Text(
              '출발한 여행부터 집계해요. 진행 중인 여행은 오늘까지 계산해요.',
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
          ],
          TextField(
            // A-7 P07
            key: const ValueKey('trip-search'),
            controller: _searchController,
            // STATE: 검색어 → 제목·목적지·태그에 맞는 여행 카드
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              labelText: '여행 검색',
              hintText: '여행 이름, 목적지, 태그',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: '검색어 지우기',
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                    ),
              filled: true,
              fillColor: Theme.of(context).colorScheme.surfaceContainer,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilterChip(
                // A-8 P07
                label: Text(
                  widget.withNavigation ? '즐겨찾기 ${_favorites.length}' : '즐겨찾기만',
                ),
                selected: _favoritesOnly,
                onSelected: (value) => setState(() => _favoritesOnly = value),
                avatar: const Icon(Icons.bookmark_border, size: 18),
              ),
              DecoratedBox(
                decoration: ShapeDecoration(
                  shape: const StadiumBorder(),
                  color: Theme.of(context).colorScheme.surfaceContainer,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: DropdownButton<TripSort>(
                    underline: const SizedBox.shrink(),
                    borderRadius: BorderRadius.circular(18),
                    style: Theme.of(context).textTheme.labelLarge,
                    icon: const Icon(Icons.expand_more, size: 18),
                    key: const ValueKey('trip-sort'),
                    value: _sort,
                    // STATE: 정렬 기준 → 각 날짜 그룹 안의 여행 순서
                    onChanged: (value) {
                      if (value != null) setState(() => _sort = value);
                    },
                    items: const [
                      DropdownMenuItem(
                        value: TripSort.newest,
                        child: Text('최신 출발일순'),
                      ),
                      DropdownMenuItem(
                        value: TripSort.oldest,
                        child: Text('오래된 출발일순'),
                      ),
                      DropdownMenuItem(
                        value: TripSort.title,
                        child: Text('이름순'),
                      ),
                    ],
                  ),
                ),
              ),
              Text(
                widget.withNavigation ? '$resultCount개' : '$resultCount개 표시',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTripSection({
    required String title,
    required List<Item> items,
    required bool wide,
    required TripStatus status,
    double titleFontSize = 24,
  }) {
    if (items.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12, left: 4),
            child: Row(
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: titleFontSize,
                    fontWeight: FontWeight.w800,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${items.length}',
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          if (widget.withNavigation)
            LayoutBuilder(
              builder: (context, box) {
                final compact = status == TripStatus.past;
                final columns = compact
                    ? (box.maxWidth < 244 ? 1 : 2)
                    : (box.maxWidth >= 820 ? 2 : 1);
                final width = (box.maxWidth - 12 * (columns - 1)) / columns;
                final height = compact
                    ? (width * 1.24).clamp(202.0, 340.0).toDouble()
                    : (width * .76).clamp(236.0, 384.0).toDouble();
                return Wrap(
                  spacing: 12,
                  runSpacing: 16,
                  children: [
                    for (final item in items)
                      SizedBox(
                        width: width,
                        height: height,
                        child: JournalCover(
                          key: ValueKey('cover-${item.id}'),
                          item: item,
                          compact: compact,
                          onTap: () => _open(item),
                          onDelete: _busyIds.contains(item.id)
                              ? null
                              : () => _deleteTrip(item),
                          onFavorite: _busyIds.contains(item.id)
                              ? null
                              : () => _toggleFavorite(item),
                        ),
                      ),
                  ],
                );
              },
            )
          else if (wide)
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 360,
                mainAxisExtent: 300,
                crossAxisSpacing: 16,
                mainAxisSpacing: 16,
              ),
              itemCount: items.length,
              itemBuilder: (context, i) {
                return TripCard(
                  item: items[i],
                  favorite: _favorites.contains(items[i].id),
                  onFavorite: _busyIds.contains(items[i].id)
                      ? null
                      : () => _toggleFavorite(items[i]),
                  onDelete: _busyIds.contains(items[i].id)
                      ? null
                      : () => _deleteTrip(items[i]),
                  onTap: () => _open(items[i]),
                  vertical: true,
                );
              },
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 14),
              itemBuilder: (context, i) {
                return TripCard(
                  item: items[i],
                  favorite: _favorites.contains(items[i].id),
                  onFavorite: _busyIds.contains(items[i].id)
                      ? null
                      : () => _toggleFavorite(items[i]),
                  onDelete: _busyIds.contains(items[i].id)
                      ? null
                      : () => _deleteTrip(items[i]),
                  onTap: () => _open(items[i]),
                );
              },
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) {
        final add = _store.loading || _store.saving ? null : () => _addTrip();
        if (!widget.withNavigation) {
          return Scaffold(
            body: _list(context),
            floatingActionButton: FloatingActionButton(
              onPressed: add,
              child: const Icon(Icons.add),
            ),
          );
        }
        return AppShell(
          pages: [
            (context) => _list(context),
            (context) => RecommendationsDialog(
              lookup: widget.lookup,
              onPlan: (suggestion) => _addTrip(suggestion: suggestion),
            ),
            (context) => Footprints(onSelect: _open),
            (context) =>
                ResultSheet(items: _items, onSelect: _open, embedded: true),
          ],
        );
      },
    );
  }

  Widget _list(BuildContext context) {
    final home = widget.withNavigation;
    return SafeArea(
      bottom: !widget.withNavigation,
      child: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        key: const PageStorageKey('home'),
        slivers: [
          if (home) ...[
            SliverAppBar(
              primary: false,
              pinned: true,
              automaticallyImplyLeading: false,
              title: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.explore_outlined,
                      size: 30,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 7),
                    const Text(
                      'Travel Booklet',
                      style: TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -.6,
                      ),
                    ),
                  ],
                ),
              ),
              titleSpacing: Booklet.gutter,
              actions: [
                IconButton(
                  tooltip: '여행 새로고침',
                  key: const ValueKey('refresh-trips'),
                  onPressed: _busyIds.isEmpty ? _retry : null,
                  icon: const Icon(Icons.refresh_rounded),
                ),
                IconButton(
                  tooltip: '화면 설정',
                  onPressed: () => showAppearance(context),
                  icon: const Icon(Icons.settings_outlined),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 4, right: 18),
                  child: Center(
                    child: FloatingActionButton.small(
                      tooltip: '여행 추가',
                      onPressed: _store.loading || _store.saving
                          ? null
                          : () => _addTrip(),
                      child: const Icon(Icons.add_rounded),
                    ),
                  ),
                ),
              ],
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  Booklet.gutter,
                  14,
                  Booklet.gutter,
                  20,
                ),
                child: Text(
                  '나의 여행',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
              ),
            ),
          ] else
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (!home || MediaQuery.sizeOf(context).width >= 370)
                          Icon(
                            Icons.explore_outlined,
                            color: Theme.of(context).colorScheme.primary,
                            size: 30,
                          ),
                        if (!home || MediaQuery.sizeOf(context).width >= 370)
                          const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '여행 수첩',
                            maxLines: home ? 2 : 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  fontSize: home ? 19 : 23,
                                  letterSpacing: -0.7,
                                ),
                          ),
                        ),
                        IconButton(
                          tooltip: '여행 새로고침',
                          key: const ValueKey('refresh-trips'),
                          onPressed: _busyIds.isEmpty ? _retry : null,
                          icon: const Icon(Icons.refresh),
                        ),
                        if (home)
                          IconButton(
                            tooltip: '화면 설정',
                            onPressed: () => showAppearance(context),
                            icon: const Icon(Icons.settings_outlined),
                          )
                        else
                          InkWell(
                            onTap: () {
                              showDialog<void>(
                                context: context,
                                builder: (dialogContext) => AlertDialog(
                                  title: const Text('프로필 안내'),
                                  content: const Text(
                                    '여행과 사진은 연결한 여행 서버에 저장돼요. 개인 정보가 담긴 사진은 올리지 마세요.',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(dialogContext),
                                      child: const Text('닫기'),
                                    ),
                                  ],
                                ),
                              );
                            },
                            borderRadius: BorderRadius.circular(30),
                            child: CircleAvatar(
                              radius: 19,
                              backgroundColor: Theme.of(
                                context,
                              ).colorScheme.secondaryContainer,
                              child: Icon(
                                Icons.person_outline,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 28),
                    Text(
                      '여행은 지나가도,',
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(fontSize: home ? 32 : 28),
                    ),
                    Text(
                      '추억은 남도록.',
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(
                            fontSize: home ? 32 : 28,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                    ),
                    const SizedBox(height: 9),
                    Text(
                      '나의 순간들을 한곳에 모아 보세요.',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (!home) _buildTripHeader(),
                  ],
                ),
              ),
            ),

          if (_store.skippedRecords > 0)
            SliverToBoxAdapter(
              child: TextButton(
                onPressed: _retry,
                child: Text('읽지 못한 여행 ${_store.skippedRecords}건 · 다시 시도'),
              ),
            ),
          if (_store.saving || (_store.loading && _items.isNotEmpty))
            const SliverToBoxAdapter(child: LinearProgressIndicator()),
          if (_store.loadError != null && _items.isNotEmpty)
            SliverToBoxAdapter(
              child: TextButton(
                onPressed: _retry,
                child: const Text('새로고침 실패 · 다시 시도'),
              ),
            ),
          SliverToBoxAdapter(
            child: Builder(
              builder: (context) {
                if (_store.loading && _items.isEmpty) {
                  return const SizedBox(
                    height: 260,
                    child: LoadingView(label: '여행 기록을 불러오는 중…', skeleton: true),
                  );
                }

                if (_store.loadError != null && _items.isEmpty) {
                  return SizedBox(
                    height: 300,
                    child: ErrorView(
                      title: '여행 기록을 불러오지 못했어요.',
                      message: '${_store.loadError}',
                      onRetry: _retry,
                    ),
                  );
                }

                final items = _items.where((item) => !item.deleted).toList();
                final visible = selectTrips(
                  items,
                  query: _query,
                  favorites: _favorites,
                  favoritesOnly: _favoritesOnly,
                  sort: _sort,
                );
                final today = DateTime.now();

                const labels = {
                  TripStatus.upcoming: '다가오는 여행',
                  TripStatus.ongoing: '진행 중인 여행',
                  TripStatus.past: '지난 여행',
                  TripStatus.unknown: '날짜 미정',
                };

                final groups = {
                  for (final status in labels.keys) status: <Item>[],
                };
                for (final item in visible) {
                  groups[tripStatus(item, today)]!.add(item);
                }

                return LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= wideBreakpoint;

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildControls(items, visible.length),
                        if (visible.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(22),
                            child: Column(
                              children: [
                                EmptyView(
                                  message: items.isEmpty
                                      ? (_hadDeletion
                                            ? '표시할 여행이 없어요. 삭제는 아래에서 실행 취소할 수 있어요.'
                                            : '아직 여행 기록이 없어요. 첫 번째 여행을 기록해 보세요.')
                                      : '검색 조건에 맞는 여행이 없어요.',
                                ),
                                if (items.isNotEmpty)
                                  TextButton(
                                    onPressed: _resetFilters,
                                    child: const Text('검색·필터 초기화'),
                                  ),
                              ],
                            ),
                          ),
                        for (final entry in labels.entries)
                          if (groups[entry.key]!.isNotEmpty)
                            _buildTripSection(
                              title: entry.value,
                              status: entry.key,
                              items: groups[entry.key]!,
                              titleFontSize: entry.key == TripStatus.unknown
                                  ? 19
                                  : 24,
                              wide: wide,
                            ),
                      ],
                    );
                  },
                );
              },
            ),
          ),

          if (widget.withNavigation)
            SliverToBoxAdapter(
              child: SizedBox(
                height: MediaQuery.paddingOf(context).bottom + 20,
              ),
            ),
        ],
      ),
    );
  }
}

class TripCard extends StatelessWidget {
  const TripCard({
    super.key,
    required this.item,
    required this.onTap,
    this.vertical = false,
    this.favorite = false,
    this.onFavorite,
    this.onDelete,
  });

  final Item item;
  final VoidCallback onTap;
  final bool vertical;
  final bool favorite;
  final VoidCallback? onFavorite;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final image = ClipRRect(
      borderRadius: BorderRadius.circular(17),
      child: NetImage(item.photoUrl),
    );

    final info = Padding(
      padding: const EdgeInsets.fromLTRB(2, 12, 2, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.titleMedium?.copyWith(fontSize: 17),
                ),
              ),
              if (onFavorite != null)
                IconButton(
                  // A-9 P03
                  key: ValueKey('favorite-${item.id}'),
                  tooltip: favorite ? '즐겨찾기 해제' : '즐겨찾기 추가',
                  isSelected: favorite,
                  onPressed: onFavorite,
                  color: Theme.of(context).colorScheme.primary,
                  icon: Icon(favorite ? Icons.bookmark : Icons.bookmark_border),
                ),
              if (onDelete != null)
                IconButton(
                  key: ValueKey('delete-${item.id}'),
                  tooltip: '여행 삭제',
                  onPressed: onDelete,
                  icon: Icon(
                    Icons.delete_outline,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              Icon(
                Icons.place_outlined,
                size: 15,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  item.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 5,
            runSpacing: 5,
            children: [
              for (final tag in item.tags.take(3))
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    tag,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: vertical
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: image),
                    info,
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AspectRatio(aspectRatio: 16 / 9, child: image),
                    info,
                  ],
                ),
        ),
      ),
    );
  }
}
