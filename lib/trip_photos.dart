// B-11 ListView + InkWell · 여행 사진 미리보기 탐색 · P03 · P06
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'api.dart' show ApiException;
import 'models.dart';
import 'photo_picker.dart';
import 'widgets.dart';
import 'trip_insights.dart';

/// Bound memory use and keep only a decoded, static image, never its file path.
Future<Uint8List> prepareTripPhoto(Uint8List bytes) async {
  // Leave room for Base64, trip metadata and notes in a 48 MiB request.
  const budget = 3 * 1024 * 1024;
  for (final edge in const [1920, 1280, 832]) {
    final png = await _encodePhoto(bytes, edge);
    if (png.length <= budget) return png;
  }
  throw const PhotoSelectionException('사진 용량이 커요. 작은 사진을 선택해 주세요.');
}

Future<Uint8List> _encodePhoto(Uint8List bytes, int edge) async {
  if (bytes.isEmpty || bytes.length > maxPhotoFileBytes) {
    throw const PhotoSelectionException('사진 한 장은 10MB 이하로 선택해 주세요.');
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  ui.Codec? codec;
  ui.Image? image;
  try {
    // This SDK entry point also supports Web, where ImageDescriptor.width/height do not.
    // It owns and disposes the ImmutableBuffer on both success and failure.
    codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (width, height) {
        if (width * height > 60000000) {
          throw const PhotoSelectionException('사진 해상도가 너무 커요. 작은 사진을 선택해 주세요.');
        }
        final ratio = math.min(1.0, edge / math.max(width, height));
        return ui.TargetImageSize(
          width: math.max(1, (width * ratio).round()),
          height: math.max(1, (height * ratio).round()),
        );
      },
    );
    image = (await codec.getNextFrame()).image;
    final encoded = await image.toByteData(format: ui.ImageByteFormat.png);
    if (encoded == null) throw const PhotoSelectionException('사진을 읽지 못했어요.');
    return Uint8List.fromList(
      encoded.buffer.asUint8List(encoded.offsetInBytes, encoded.lengthInBytes),
    );
  } on PhotoSelectionException {
    rethrow;
  } catch (_) {
    throw const PhotoSelectionException(
      '지원하지 않거나 손상된 사진이에요. JPG, PNG 등 다른 사진을 선택해 주세요.',
    );
  } finally {
    image?.dispose();
    codec?.dispose();
  }
}

Future<List<Uint8List>> selectTripPhotos(
  TripPhotoPicker picker,
  int limit,
) async {
  final picked = await picker(limit: limit);
  if (picked.length > limit) {
    throw PhotoSelectionException('사진은 $limit장까지 선택해 주세요.');
  }
  final images = <Uint8List>[];
  for (final bytes in picked) {
    images.add(await prepareTripPhoto(bytes));
  }
  return images;
}

Widget tripPhotoImage(Uint8List? bytes, String fallback, {int? cacheWidth}) =>
    bytes == null
    ? NetImage(fallback)
    : Image.memory(
        bytes,
        fit: BoxFit.cover,
        cacheWidth: cacheWidth,
        errorBuilder: (_, _, _) => NetImage(fallback),
      );

/// B-3/B-10: title and gallery replace the one existing hero image.
class TripPhotoGallery extends StatefulWidget {
  const TripPhotoGallery({
    super.key,
    required this.item,
    required this.onChanged,
    this.pickPhotos,
    this.enabled = true,
    this.afterCover,
  });
  final Item item;
  final Future<void> Function(List<Uint8List>) onChanged;
  final TripPhotoPicker? pickPhotos;
  final bool enabled;
  final Widget? afterCover;
  @override
  State<TripPhotoGallery> createState() => _TripPhotoGalleryState();
}

class _TripPhotoGalleryState extends State<TripPhotoGallery> {
  var _pages = PageController(keepPage: false);
  int _page = 0;
  bool _busy = false;
  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant TripPhotoGallery oldWidget) {
    super.didUpdateWidget(oldWidget);
    final today = DateTime.now();
    if (canManageTripPhotos(oldWidget.item, today) !=
        canManageTripPhotos(widget.item, today)) {
      final old = _pages;
      _page = 0;
      _pages = PageController(keepPage: false);
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
  }

  void _showPage(int index, int count) {
    final target = index.clamp(0, math.max(0, count - 1)).toInt();
    final old = _pages;
    // A fresh position avoids clamping against the previous photo count's extent.
    setState(() {
      _page = target;
      _pages = PageController(initialPage: target, keepPage: false);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  void _error(Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            error is PhotoSelectionException
                ? error.message
                : error is ApiException
                ? error.message
                : '사진을 변경하지 못했어요. 다시 시도해 주세요.',
          ),
        ),
      );
  }

  Future<void> _pick({bool replace = false}) async {
    if (_busy ||
        !widget.enabled ||
        !canManageTripPhotos(widget.item, DateTime.now())) {
      return;
    }
    final limit = replace ? 1 : maxTripPhotos - widget.item.photos.length;
    if (limit <= 0) return;
    setState(() => _busy = true);
    try {
      final prepared = await selectTripPhotos(
        widget.pickPhotos ?? pickTripPhotos,
        limit,
      );
      if (prepared.isEmpty) return;
      if (!mounted || !canManageTripPhotos(widget.item, DateTime.now())) return;
      final photos = [...widget.item.photos];
      final target = replace ? _page : photos.length;
      if (replace && photos.isNotEmpty) {
        photos[_page] = prepared.single;
      } else {
        photos.addAll(prepared);
      }
      if (photos.length > maxTripPhotos) {
        throw const PhotoSelectionException('여행당 사진은 최대 $maxTripPhotos장이에요.');
      }
      // STATE: 선택한 이미지 바이트 → 여행 서버, B/C에 전달.
      await widget.onChanged(photos);
      if (mounted) _showPage(target, photos.length);
    } catch (error) {
      _error(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove() async {
    if (_busy ||
        !widget.enabled ||
        widget.item.photos.isEmpty ||
        !canManageTripPhotos(widget.item, DateTime.now())) {
      return;
    }
    setState(() => _busy = true);
    try {
      final photos = [...widget.item.photos]..removeAt(_page);
      await widget.onChanged(photos);
      if (mounted) _showPage(_page, photos.length);
    } catch (error) {
      _error(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _cover(BuildContext context, List<Uint8List> photos, int index) {
    final bytes = photos.isEmpty ? null : photos[index];
    final image = tripPhotoImage(bytes, widget.item.photoUrl);
    return GestureDetector(
      onTap: () => showDialog<void>(
        context: context,
        useSafeArea: false,
        builder: (dialog) => Dialog.fullscreen(
          backgroundColor: Colors.black,
          child: Stack(
            fit: StackFit.expand,
            children: [
              InteractiveViewer(
                maxScale: 5,
                child: Center(
                  child: bytes == null
                      ? NetImage(widget.item.photoUrl)
                      : Image.memory(
                          bytes,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) =>
                              NetImage(widget.item.photoUrl),
                        ),
                ),
              ),
              SafeArea(
                child: Align(
                  alignment: Alignment.topRight,
                  child: IconButton(
                    tooltip: '닫기',
                    onPressed: () => Navigator.pop(dialog),
                    icon: const Icon(Icons.close, color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      child: index == 0 && !MediaQuery.disableAnimationsOf(context)
          ? Hero(tag: 'trip-cover-${widget.item.id}', child: image)
          : image,
    );
  }

  @override
  Widget build(BuildContext context) {
    final eligible = canManageTripPhotos(widget.item, DateTime.now());
    final photos = eligible ? widget.item.photos : const <Uint8List>[];
    final canPick = widget.pickPhotos != null || localPhotoPickingSupported;
    final active = !_busy && widget.enabled && eligible;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: AspectRatio(
            aspectRatio: 4 / 3,
            child: PageView.builder(
              key: const ValueKey('trip-photo-pages'),
              controller: _pages,
              itemCount: math.max(1, photos.length),
              onPageChanged: (value) => setState(() => _page = value),
              itemBuilder: (_, index) => Semantics(
                label: photos.isEmpty ? '목적지 기본 사진' : '여행 사진 ${index + 1}',
                child: _cover(context, photos, index),
              ),
            ),
          ),
        ),
        if (widget.afterCover != null) ...[
          widget.afterCover!,
          const SizedBox(height: 22),
          if (eligible)
            Text('여행 사진', style: Theme.of(context).textTheme.titleLarge),
        ],
        if (photos.isNotEmpty) ...[
          const SizedBox(height: 10),
          SizedBox(
            height: 68,
            child: ListView.separated(
              // B-11 P06
              key: const ValueKey('photo-thumbnails'),
              scrollDirection: Axis.horizontal,
              itemCount: photos.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, index) => Semantics(
                selected: _page == index,
                button: true,
                label: '사진 ${index + 1} 보기',
                child: InkWell(
                  key: ValueKey('photo-thumbnail-$index'),
                  onTap: _busy
                      ? null
                      : () {
                          // STATE: 썸네일 선택 → 큰 사진과 선택 테두리 동기화.
                          if (MediaQuery.disableAnimationsOf(context)) {
                            _pages.jumpToPage(index);
                            return;
                          }
                          _pages.animateToPage(
                            index,
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeInOut,
                          );
                        },
                  borderRadius: BorderRadius.circular(12),
                  child: AnimatedContainer(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 200),
                    width: 80,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _page == index
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.secondaryContainer,
                        width: 2,
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: tripPhotoImage(
                        photos[index],
                        widget.item.photoUrl,
                        cacheWidth: 200,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
        if (eligible) ...[
          const SizedBox(height: 8),
          if (photos.isNotEmpty || widget.afterCover == null)
            Center(
              child: Text(
                '${_page + 1} / ${math.max(1, photos.length)}',
                key: const ValueKey('photo-page-indicator'),
              ),
            ),
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton.icon(
                key: const ValueKey('add-trip-photo'),
                onPressed: active && canPick && photos.length < maxTripPhotos
                    ? () => _pick()
                    : null,
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: const Text('사진 추가'),
              ),
              IconButton(
                tooltip: '현재 사진 바꾸기',
                onPressed: active && canPick && photos.isNotEmpty
                    ? () => _pick(replace: true)
                    : null,
                icon: const Icon(Icons.swap_horiz),
              ),
              IconButton(
                tooltip: '현재 사진 삭제',
                onPressed: active && photos.isNotEmpty ? _remove : null,
                icon: const Icon(Icons.delete_outline),
              ),
              Text(
                '${photos.length} / $maxTripPhotos장',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          if (photos.isEmpty)
            Text(
              '추가한 사진은 여행 서버에 저장돼요.',
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          if (!canPick)
            const Text(
              '사진은 아이폰, 안드로이드 또는 웹에서 추가할 수 있어요.',
              style: TextStyle(fontSize: 11),
            ),
          if (_busy) const LinearProgressIndicator(),
        ] else
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              tripStatus(widget.item, DateTime.now()) == TripStatus.upcoming
                  ? '예정된 여행은 목적지 기본 사진만 표시해요. 여행 시작 후 사진을 추가할 수 있어요.'
                  : '여행 날짜를 확인하면 사진을 추가할 수 있어요.',
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}
