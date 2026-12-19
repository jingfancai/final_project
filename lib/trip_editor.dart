// B-8 TripEditor · 여행 정보 수정 · P05
// A-11 TripEditor · 여행 추가 · P05
import 'package:flutter/material.dart';
import 'dart:typed_data';
import 'models.dart';
import 'photo_picker.dart';
import 'trip_photos.dart';
import 'place_info.dart';
import 'screens/e_recommendations_dialog.dart';
import 'trip_insights.dart';
import 'destinations.dart';

/// The same form and input validation are used for creating and editing trips.
class TripEditor extends StatefulWidget {
  const TripEditor({
    super.key,
    this.item,
    this.initialTitle,
    this.initialDestination,
    this.initialPlace,
    this.initialTags = const [],
    required this.save,
  });
  final Item? item;
  final String? initialTitle;
  final DestinationInfo? initialPlace;
  final String? initialDestination;
  final List<String> initialTags;
  final TripChange save;

  @override
  State<TripEditor> createState() => _TripEditorState();
}

class _TripEditorState extends State<TripEditor> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _destination;
  late final TextEditingController _start;
  late final TextEditingController _end;
  late final TextEditingController _tags;
  late final List<Uint8List> _photos = [...?widget.item?.photos];
  bool _picking = false;
  bool get _locked => _picking || _saving;
  Future<void> _attach() async {
    if (_locked || _photos.length >= maxTripPhotos) return;
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final images = await selectTripPhotos(
        pickTripPhotos,
        maxTripPhotos - _photos.length,
      );
      if (mounted) setState(() => _photos.addAll(images));
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is PhotoSelectionException
              ? error.message
              : '사진을 불러오지 못했어요. 다시 선택해 주세요.',
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Widget _section(IconData icon, String title) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 14),
    child: Row(
      children: [
        Icon(icon, size: 19, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
      ],
    ),
  );

  bool _saving = false;
  String? _error;
  TripSuggestion? _picked;
  late final List<DestinationInfo> _stops = [...?widget.item?.stops];
  Future<void> _addStop() async {
    final suggestion = await showDialog<TripSuggestion>(
      context: context,
      builder: (_) => const RecommendationsDialog(),
    );
    if (!mounted || suggestion == null) return;
    final place =
        suggestion.place ?? resolveDestination(suggestion.destination);
    if (place == null) return;
    final key = place.cityKey ?? place.countryCode;
    if ([?_place, ..._stops].any((p) => (p.cityKey ?? p.countryCode) == key)) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('이미 선택한 여행지예요.')));
      return;
    }
    setState(() => _stops.add(place));
  }

  Future<void> _changePlace() async {
    final next = await showDialog<TripSuggestion>(
      context: context,
      builder: (_) => const RecommendationsDialog(),
    );
    if (!mounted || next == null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      final oldTitle =
          _picked?.title ?? widget.initialTitle ?? widget.item?.displayTitle;
      if (_title.text.isEmpty ||
          (_title.text == oldTitle &&
              (widget.item == null ||
                  _picked != null ||
                  oldTitle ==
                      '${widget.item!.selectedPlace?.cityName ?? widget.item!.destinationName} 여행'))) {
        _title.text = next.title;
      }
      _picked = next;
      _destination.text = next.destination;
    });
  }

  String _iso(DateTime value) => value.toIso8601String().substring(0, 10);

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    final dates = item == null ? null : TripDates.fromItem(item);
    final start = dates?.start ?? DateTime.now().add(const Duration(days: 7));
    _title = TextEditingController(
      text: item?.displayTitle ?? widget.initialTitle ?? '',
    );
    _destination = TextEditingController(
      text: item?.destinationName ?? widget.initialDestination ?? '',
    );
    _start = TextEditingController(text: _iso(start));
    _end = TextEditingController(text: _iso(dates?.end ?? start));
    _tags = TextEditingController(
      text: (item?.tags ?? widget.initialTags).join(', '),
    );
  }

  @override
  void dispose() {
    for (final c in [_title, _destination, _start, _end, _tags]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pick(TextEditingController controller) async {
    final parsed = DateTime.tryParse(controller.text) ?? DateTime.now();
    final initial = parsed.isBefore(DateTime(1900))
        ? DateTime(1900)
        : parsed.isAfter(DateTime(2200, 12, 31))
        ? DateTime(2200, 12, 31)
        : parsed;
    final value = await showDatePicker(
      context: context,
      helpText: controller == _start ? '출발일 선택' : '도착일 선택',
      initialDate: initial,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200, 12, 31),
    );
    if (value != null && mounted) setState(() => controller.text = _iso(value));
  }

  DestinationInfo? get _selection {
    final picked = _picked;
    if (picked != null) {
      return _destination.text.trim() == picked.destination
          ? picked.place
          : null;
    }
    final original = widget.item?.destinationName ?? widget.initialDestination;
    return _destination.text.trim() == original
        ? widget.item?.selectedPlace ?? widget.initialPlace
        : null;
  }

  DestinationInfo? get _place =>
      _selection ?? resolveDestination(_destination.text);

  Item get _draft =>
      (widget.item ?? const Item(id: 0, title: '', subtitle: '', image: ''))
          .copyWith(startDate: _start.text.trim(), endDate: _end.text.trim());
  bool get _photosAllowed =>
      _date(_start.text) == null &&
      _date(_end.text) == null &&
      _end.text.trim().compareTo(_start.text.trim()) >= 0 &&
      canManageTripPhotos(_draft, DateTime.now());

  // STATE: 서버 저장이 끝날 때까지 폼과 입력값을 유지한다.
  Future<void> _save() async {
    if (_locked) return;
    final invalid = _form.currentState!.validateGranularly();
    if (invalid.isNotEmpty) {
      FocusManager.instance.primaryFocus?.unfocus();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && invalid.first.mounted) {
          Scrollable.ensureVisible(invalid.first.context, alignment: .15);
        }
      });
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final original =
        widget.item ??
        Item(id: 0, title: '', subtitle: '', image: defaultTripPhoto);
    final destination = _place;
    try {
      final saved = await widget.save(
        original.copyWith(
          title:
              widget.item != null &&
                  _title.text.trim() == original.displayTitle &&
                  _destination.text.trim() == original.destinationName
              ? original.title
              : _title.text.trim(),
          photos: _photosAllowed ? _photos : original.photos,
          tags: _tags.text
              .split(RegExp('[,，\\n]'))
              .map((tag) => tag.trim())
              .where((tag) => tag.isNotEmpty)
              .toSet()
              .toList(),
          selectedPlace: destination,
          stops: List.unmodifiable(
            _stops.where(
              (p) =>
                  (p.cityKey ?? p.countryCode) !=
                  (destination?.cityKey ?? destination?.countryCode),
            ),
          ),
          destination: _destination.text.trim(),
          countryCode: destination?.countryCode ?? '',
          image: destination?.photoUrl ?? defaultTripPhoto,
          startDate: _start.text.trim(),
          endDate: _end.text.trim(),
        ),
      );
      if (mounted) Navigator.pop(context, saved);
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '$error';
        });
      }
    }
  }

  Widget _field(
    String key,
    String label,
    TextEditingController controller, {
    String? Function(String?)? validator,
    Widget? suffix,
    ValueChanged<String>? onChanged,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      key: ValueKey(key),
      controller: controller,
      enabled: !_locked,
      maxLength: 100,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        counterText: '',
        suffixIcon: suffix,
      ),
      validator:
          validator ??
          (value) => value == null || value.trim().isEmpty ? '필수 항목입니다.' : null,
    ),
  );

  String? _date(String? value) =>
      value == null ||
          !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value.trim()) ||
          int.parse(value.trim().substring(0, 4)) < 1900 ||
          int.parse(value.trim().substring(0, 4)) > 2200 ||
          TripDates.parse(value.trim().replaceAll('-', '.')) == null
      ? '올바른 날짜를 입력해 주세요 (YYYY-MM-DD).'
      : null;

  Widget _dateInput(
    String key,
    String label,
    TextEditingController controller,
    FormFieldValidator<String> validate,
  ) {
    final value = _date(controller.text) == null
        ? DateTime.tryParse(controller.text.trim())
        : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 6),
          Focus(
            child: Builder(
              builder: (context) {
                final editing = Focus.of(context).hasFocus;
                final formatted = value != null && !editing;
                return TextFormField(
                  key: ValueKey(key),
                  controller: controller,
                  enabled: !_locked,
                  validator: validate,
                  onChanged: (_) => setState(() {}),
                  style: formatted
                      ? const TextStyle(color: Colors.transparent)
                      : null,
                  decoration: InputDecoration(
                    hintText: 'YYYY-MM-DD',
                    prefixIconConstraints: const BoxConstraints(minHeight: 48),
                    prefixIcon: formatted
                        ? IgnorePointer(
                            child: Padding(
                              padding: const EdgeInsets.only(left: 16),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth:
                                      MediaQuery.sizeOf(context).width < 360
                                      ? 145
                                      : 195,
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    '${value.year}년 ${value.month}월 ${value.day}일',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodyLarge,
                                  ),
                                ),
                              ),
                            ),
                          )
                        : null,
                    suffixIcon: IconButton(
                      tooltip: '$label 선택',
                      onPressed: _locked ? null : () => _pick(controller),
                      icon: const Icon(Icons.calendar_month_outlined),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final panel = theme.brightness == Brightness.dark
        ? theme.colorScheme.surfaceContainer
        : theme.colorScheme.surface;
    final phone = MediaQuery.sizeOf(context).width < 600;
    final body = Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Row(
            children: [
              TextButton(
                onPressed: _locked ? null : () => Navigator.pop(context),
                child: const Text('취소'),
              ),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    widget.item == null ? '새로운 여행' : '여행 정보 수정',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ),
              FilledButton(
                onPressed: _locked ? null : _save,
                child: Text(_saving ? '저장 중…' : '저장'),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        if (_locked)
          LinearProgressIndicator(
            semanticsLabel: _picking ? '사진 준비 중' : '여행 저장 중',
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              _error!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        Expanded(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
            child: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _section(Icons.place_outlined, '기본 정보'),
                  _field('trip-title', '여행 이름', _title),
                  _field(
                    'trip-destination',
                    '목적지',
                    _destination,
                    validator: (value) {
                      final name = value?.trim() ?? '';
                      if (name.isEmpty) return '필수 항목입니다.';
                      if (_place == null &&
                          name != widget.item?.destinationName) {
                        return '세계 여행지 검색에서 목적지를 선택해 주세요.';
                      }
                      return null;
                    },
                    suffix: IconButton(
                      tooltip: '세계 여행지 검색',
                      icon: const Icon(Icons.travel_explore),
                      onPressed: _locked ? null : _changePlace,
                    ),
                    // STATE: 목적지 → 자동 인식 국가·안내문 (추가 입력 불필요)
                    onChanged: (_) => setState(() {}),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      _destination.text.trim().isEmpty
                          ? '도시 이름을 입력하면 국가를 자동으로 인식해요.'
                          : _place == null
                          ? '국가를 인식하지 못했어요. 세계 여행지 검색에서 선택해 주세요.'
                          : '자동 인식 국가: ${_place!.countryName}',
                      key: const ValueKey('destination-country'),
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (_place case final place? when place.hasCoordinates)
                    PlaceInfo(
                      place: place,
                      status: tripStatus(_draft, DateTime.now()),
                    ),
                  for (final stop in _stops)
                    InputChip(
                      label: Text(
                        '${stop.cityName} · ${stop.countryName}',
                        overflow: TextOverflow.ellipsis,
                      ),
                      onDeleted: _locked
                          ? null
                          : () => setState(() => _stops.remove(stop)),
                    ),
                  TextButton.icon(
                    onPressed: _locked ? null : _addStop,
                    icon: const Icon(Icons.add_location_alt_outlined),
                    label: const Text('경유지 추가'),
                  ),
                  _section(Icons.calendar_month_outlined, '여행 기간'),
                  _dateInput('trip-start', '출발일', _start, _date),
                  _dateInput('trip-end', '종료일', _end, (value) {
                    final error = _date(value);
                    if (error != null) return error;
                    if (_date(_start.text) == null &&
                        value!.trim().compareTo(_start.text.trim()) < 0) {
                      return '종료일은 출발일보다 빠를 수 없어요.';
                    }
                    return null;
                  }),
                  _section(Icons.edit_note_outlined, '태그'),
                  // STATE: Tag 입력 → 여행 데이터.
                  TextFormField(
                    key: const ValueKey('trip-tags'),
                    controller: _tags,
                    enabled: !_locked,
                    maxLength: 500,
                    decoration: const InputDecoration(
                      labelText: '태그',
                      hintText: '쉼표로 구분해 주세요 (예: 휴가, 맛집)',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (!_photosAllowed && _photos.isNotEmpty)
                    const Text('예정 여행은 사진 변경 사항을 저장하지 않아요. 기존 사진은 유지돼요.'),
                  if (_photosAllowed) ...[
                    _section(
                      Icons.photo_library_outlined,
                      '사진 ${_photos.length} / $maxTripPhotos',
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (var i = 0; i < _photos.length; i++)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: SizedBox.square(
                              dimension: 90,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  Image.memory(
                                    _photos[i],
                                    fit: BoxFit.cover,
                                    cacheWidth: 240,
                                    errorBuilder: (_, _, _) =>
                                        const Icon(Icons.broken_image_outlined),
                                  ),
                                  Align(
                                    alignment: Alignment.topRight,
                                    child: IconButton.filled(
                                      style: IconButton.styleFrom(
                                        backgroundColor: Colors.black54,
                                        foregroundColor: Colors.white,
                                      ),
                                      tooltip: '사진 ${i + 1} 삭제',
                                      icon: const Icon(Icons.close, size: 18),
                                      onPressed: _locked
                                          ? null
                                          : () => setState(
                                              () => _photos.removeAt(i),
                                            ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (_photos.length < maxTripPhotos &&
                            localPhotoPickingSupported)
                          OutlinedButton.icon(
                            onPressed: _locked ? null : _attach,
                            icon: const Icon(
                              Icons.add_photo_alternate_outlined,
                            ),
                            label: const Text('사진 선택'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      '저장할 때 사진도 함께 반영돼요. 한 장당 최대 10MB예요.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
    return PopScope(
      canPop: !_locked,
      child: phone
          ? Dialog.fullscreen(
              backgroundColor: panel,
              child: SafeArea(child: body),
            )
          : Dialog(
              backgroundColor: panel,
              child: SizedBox(width: 520, height: 760, child: body),
            ),
    );
  }
}
