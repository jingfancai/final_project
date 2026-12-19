// 화면 B — 여행 상세 · 디자인 가이드 대응표
// B-1 AppBar + BackButton · 여행 제목줄 · P03
// B-2 TabBar + TabBarView · 여행 정보·여행 기록 탭 · P04
// B-3 TripPhotoGallery + Text · 대표 사진·여행 제목 · P02 · P08
// B-4 Wrap(Chip) · 여행 태그 · P06
// B-5 OutlinedButton · 여행 즐겨찾기 · P03
// B-6 FilledButton + AlertDialog · 여행 추억 카드 만들기 · P07
// B-7 TravelNotesTimeline · 여행 기록 타임라인 · P01 · P09
// B-8 IconButton + TripEditor · 여행 정보 수정 · P05
// B-9 Text + TextFormField · 여행 후기 · P02
// B-10 TripPhotoGallery · 여행 사진 슬라이드 · P03 · P06
// B-12 TravelPlansSection · 여행 일정 카드 · P01 · P03
import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../api.dart';
import '../trip_store.dart';
import '../models.dart';
import '../place_info.dart';
import '../trip_editor.dart';
import '../trip_insights.dart';
import '../travel_memory_card.dart';
import '../trip_photos.dart';
import '../photo_picker.dart';
import '../trip_plans.dart';
import '../travel_plans_section.dart';
import '../travel_notes.dart';

class DetailScreen extends StatefulWidget {
  const DetailScreen({
    super.key,
    required this.item,
    this.confirmDelete,
    this.loadNotes = fetchNotes,
    this.save = previewTripChange,
    this.pickPhotos,
    this.pickNotePhoto,
    this.store,
    this.plans,
    this.onPlansChanged,
    this.now = DateTime.now,
  });

  final TripStore? store;
  final Map<int, List<TravelPlan>>? plans;
  final bool Function(int, List<TravelPlan>)? onPlansChanged;
  final DateTime Function() now;
  final Future<bool?> Function(Item)? confirmDelete;
  final Item item;
  final NotesLoader loadNotes;
  final TripChange save;
  final TripPhotoPicker? pickNotePhoto;
  final TripPhotoPicker? pickPhotos;

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  late Item _preview = widget.item;
  Item get _item => widget.store?.record(widget.item.id).item ?? _preview;
  void _updated(Item saved) {
    if (mounted && widget.store == null) setState(() => _preview = saved);
  }

  List<TravelPlan> _plans() =>
      widget.store?.record(_item.id).plans ??
      (widget.plans ?? _localPlans)[_item.id] ??
      const [];
  void _changed() {
    if (mounted) setState(() {});
  }

  bool _saving = false;
  final Map<int, List<TravelPlan>> _localPlans = {};
  late final Timer _clock;
  @override
  void initState() {
    super.initState();
    widget.store?.addListener(_changed);
    _clock = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    widget.store?.removeListener(_changed);
    _clock.cancel();
    _reviewDraft.dispose();
    super.dispose();
  }

  final _reviewDraft = TextEditingController();
  bool _writing = false;
  String? _reviewError;

  Future<void> _saveReview({bool remove = false}) async {
    if (_saving || !canReviewTrip(_item, widget.now())) return;
    final value = remove ? '' : _reviewDraft.text.trim();
    if (remove) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('후기를 삭제할까요?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('취소'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('삭제'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true || _saving) return;
    } else if (value.isEmpty) {
      setState(() => _reviewError = '후기를 입력해 주세요.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _reviewError = null;
    });
    try {
      final saved = await widget.save(_item.copyWith(review: value));
      if (!mounted) return;
      _updated(saved);
      setState(() => _writing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(remove ? '후기를 삭제했어요.' : '후기를 저장했어요.')),
      );
    } catch (_) {
      if (mounted) setState(() => _reviewError = '후기를 변경하지 못했어요. 다시 시도해 주세요.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _reviewSection(bool busy) {
    final item = _item;
    final now = widget.now();
    final allowed = canReviewTrip(item, now);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('여행 후기', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 10),
        if (allowed && _writing) ...[
          TextFormField(
            key: const ValueKey('trip-review'),
            controller: _reviewDraft,
            enabled: !busy,
            autofocus: true,
            minLines: 3,
            maxLines: 7,
            maxLength: 2000,
            decoration: InputDecoration(
              hintText: '여행에서 느낀 점을 남겨 보세요.',
              errorText: _reviewError,
            ),
          ),
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: busy ? null : () => setState(() => _writing = false),
                child: const Text('취소'),
              ),
              FilledButton(
                onPressed: busy ? null : () => _saveReview(),
                child: const Text('후기 저장'),
              ),
              if (item.review.isNotEmpty)
                TextButton(
                  onPressed: busy ? null : () => _saveReview(remove: true),
                  child: const Text('후기 삭제'),
                ),
            ],
          ),
        ] else ...[
          Text(
            allowed
                ? (item.review.isEmpty ? '아직 작성한 후기가 없어요.' : item.review)
                : reviewRestriction(item, now),
            key: const ValueKey('detail-review'),
          ),
          if (allowed)
            TextButton.icon(
              key: const ValueKey('write-review'),
              icon: const Icon(Icons.edit_note_outlined),
              label: Text(item.review.isEmpty ? '후기 작성' : '후기 수정'),
              onPressed: busy
                  ? null
                  : () {
                      _reviewDraft.text = item.review;
                      setState(() {
                        _writing = true;
                        _reviewError = null;
                      });
                    },
            ),
        ],
      ],
    );
  }

  Future<bool> _changePlans(List<TravelPlan> plans) async {
    if (!canChangeTravelPlans(_item, _plans(), plans, widget.now())) {
      return false;
    }
    if (widget.store != null) {
      await widget.store!.save(_item, plans: plans);
      return true;
    }
    if (widget.onPlansChanged != null &&
        !widget.onPlansChanged!(_item.id, plans)) {
      return false;
    }
    setState(
      () => (widget.plans ?? _localPlans)[_item.id] = sortedTravelPlans(plans),
    );
    return true;
  }

  Future<void> _editTrip() async {
    final saved = await showDialog<Item>(
      useSafeArea: MediaQuery.sizeOf(context).width >= 600,
      context: context,
      barrierDismissible: false,
      builder: (_) => TripEditor(item: _item, save: widget.save),
    );
    if (mounted && saved != null) {
      _updated(saved);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('여행 정보를 저장했어요.'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _favorite() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final saved = await widget.save(
        _item.copyWith(favorite: !_item.favorite),
      );
      _updated(saved);
      HapticFeedback.selectionClick();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$error')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _changePhotos(List<Uint8List> photos) async {
    if (_saving || !canManageTripPhotos(_item, DateTime.now())) return;
    setState(() => _saving = true);
    try {
      final saved = await widget.save(_item.copyWith(photos: photos));
      _updated(saved);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _saving || (widget.store?.saving ?? false);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _item.displayTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            if (widget.confirmDelete != null)
              IconButton(
                tooltip: '여행 삭제',
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: busy
                    ? null
                    : () async {
                        final item = _item;
                        if (await widget.confirmDelete!(item) == true &&
                            context.mounted) {
                          Navigator.of(context).pop(item);
                        }
                      },
              ),
            IconButton(
              onPressed: busy ? null : _editTrip, // B-8 P05
              icon: const Icon(Icons.edit_outlined),
              tooltip: '여행 정보 수정',
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: '여행 정보'),
              Tab(text: '여행 기록'),
            ],
          ),
        ),
        body: Stack(
          children: [
            TabBarView(
              children: [
                _InfoTab(
                  item: _item,
                  reviewSection: _reviewSection(busy),
                  status: tripStatus(_item, widget.now()),
                  title: _item.displayTitle,
                  onFavorite: busy ? null : _favorite,
                  onPhotosChanged: _changePhotos,
                  pickPhotos: widget.pickPhotos,
                  photosEnabled: !busy,
                  plans: showTravelPlans(_item, widget.now())
                      ? TravelPlansSection(
                          item: () => _item,
                          plans: _plans,
                          onChanged: _changePlans,
                          now: widget.now,
                        )
                      : null,
                ),
                TravelNotesTimeline(
                  save: widget.store?.persistent == true
                      ? (notes) async {
                          await widget.store!.save(_item, notes: notes);
                        }
                      : null,
                  item: () => _item,
                  load: widget.loadNotes,
                  now: widget.now,
                  pickPhoto: widget.pickNotePhoto,
                ),
              ],
            ),
            if (busy)
              const Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: LinearProgressIndicator(),
              ),
          ],
        ),
      ),
    );
  }
}

class _InfoTab extends StatelessWidget {
  const _InfoTab({
    required this.status,
    required this.reviewSection,
    required this.item,
    required this.title,
    required this.onFavorite,
    required this.onPhotosChanged,
    this.pickPhotos,
    required this.photosEnabled,
    required this.plans,
  });

  final Item item;
  final String title;
  final VoidCallback? onFavorite;
  final Future<void> Function(List<Uint8List>) onPhotosChanged;
  final TripPhotoPicker? pickPhotos;
  final bool photosEnabled;
  final TripStatus status;
  final Widget reviewSection;
  final Widget? plans;
  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final width = MediaQuery.sizeOf(context).width;
    final horizontal = width > 896 ? (width - 860) / 2 : 18.0;
    return ListView(
      padding: EdgeInsets.fromLTRB(horizontal, 12, horizontal, 24),
      children: [
        // B-3 P02 · P08 / B-10 P03 · P06: the single existing hero photo location.
        TripPhotoGallery(
          item: item,
          onChanged: onPhotosChanged,
          pickPhotos: pickPhotos,
          enabled: photosEnabled,
          afterCover: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 20),
              Text(title, style: text.headlineMedium?.copyWith(fontSize: 27)),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.location_on_outlined,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    size: 18,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      [
                        item.displayLocation,
                        item.compactDates,
                      ].where((v) => v.isNotEmpty).toSet().join('\n'),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    Icons.route_outlined,
                    color: Theme.of(context).colorScheme.primary,
                    size: 18,
                  ),
                  SizedBox(width: 6),
                  Text(
                    switch (status) {
                      TripStatus.ongoing => '여행 중',
                      TripStatus.upcoming => '다가오는 여행',
                      TripStatus.past => '지난 여행',
                      TripStatus.unknown => '날짜 미정',
                    },
                    style: TextStyle(
                      letterSpacing: 0,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ],
              ),
              if (item.tags.isNotEmpty) const SizedBox(height: 12),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  for (final tag in item.tags)
                    Chip(
                      avatar: const Icon(Icons.sell_outlined, size: 14),
                      label: Text(tag),
                      visualDensity: VisualDensity.compact,
                      backgroundColor: Theme.of(
                        context,
                      ).colorScheme.secondaryContainer,
                      side: BorderSide.none,
                    ),
                ],
              ),
              if (item.destinationInfo case final place?
                  when place.hasCoordinates)
                ExpansionTile(
                  key: const ValueKey('trip-location-info'),
                  tilePadding: EdgeInsets.zero,
                  leading: const Icon(Icons.map_outlined),
                  title: Text(status == TripStatus.past ? '지도' : '지도 · 현지 날씨'),
                  children: [PlaceInfo(place: place, status: status)],
                ),
              if (plans != null) ...[
                const SizedBox(height: 24),
                plans!, // B-12 P03
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        reviewSection, // B-9 P02
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: onFavorite, // B-5 P03
          icon: Icon(item.favorite ? Icons.bookmark : Icons.bookmark_border),
          label: Text(item.favorite ? '즐겨찾기 해제' : '이 여행 보관하기'),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: canCreateMemory(item, DateTime.now())
              ? () => showTravelMemory(context, item)
              : null,
          icon: const Icon(Icons.auto_awesome),
          label: const Text('여행 추억 카드 만들기'),
        ),
        if (!canCreateMemory(item, DateTime.now()))
          Text(
            memoryRestriction,
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}
