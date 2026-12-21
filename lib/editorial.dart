import 'package:flutter/material.dart';
import 'design.dart';
import 'models.dart';
import 'trip_insights.dart';
import 'trip_photos.dart';

String? departureLabel(Item item, DateTime today) {
  final dates = TripDates.fromItem(item);
  if (dates == null) return null;
  final days = dates.start
      .difference(DateTime.utc(today.year, today.month, today.day))
      .inDays;
  return days > 0 ? '출발 $days일 전' : null;
}

class PhotoCaption extends StatelessWidget {
  const PhotoCaption({
    super.key,
    required this.photo,
    required this.title,
    required this.caption,
    this.badge,
    this.actions = const [],
    this.compact = false,
  });
  final Widget photo;
  final String title, caption;
  final String? badge;
  final List<Widget> actions;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final inset = compact ? 10.0 : 18.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(Booklet.radius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: const Color(0xFF244540), child: photo),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  Color(0x10000000),
                  Color(0xD9000000),
                ],
                stops: [0, .32, 1],
              ),
            ),
          ),
          Positioned(
            top: 8,
            right: 8,
            left: 8,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (badge != null)
                  Flexible(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .94),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        child: Text(
                          badge!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF124F47),
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (badge == null) const Spacer(),
                if (actions.isNotEmpty)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black45,
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: IconButtonTheme(
                      data: IconButtonThemeData(
                        style: IconButton.styleFrom(
                          foregroundColor: Colors.white,
                          disabledForegroundColor: Colors.white60,
                          iconSize: 20,
                          minimumSize: const Size(40, 44),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: actions,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Positioned(
            left: inset,
            right: inset,
            bottom: inset,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: compact ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 17 : 26,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.6,
                    color: Colors.white,
                    height: 1.18,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  caption,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 12 : 14,
                    color: Colors.white,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class JournalCover extends StatelessWidget {
  const JournalCover({
    super.key,
    required this.item,
    required this.compact,
    required this.onTap,
    required this.onDelete,
    required this.onFavorite,
  });
  final Item item;
  final bool compact;
  final VoidCallback onTap;
  final VoidCallback? onDelete, onFavorite;
  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final photo = tripPhotoImage(
      canManageTripPhotos(item, today) ? item.photos.firstOrNull : null,
      item.photoUrl,
      cacheWidth: compact ? 600 : 1080,
    );
    final status = tripStatus(item, today);
    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: PhotoCaption(
            compact: compact,
            photo: MediaQuery.disableAnimationsOf(context)
                ? photo
                : Hero(tag: 'trip-cover-${item.id}', child: photo),
            title: item.displayTitle,
            caption: compact || item.tags.isEmpty
                ? item.displayCaption
                : [
                    item.displayCaption,
                    item.tags.take(3).map((tag) => '#$tag').join(' '),
                  ].join('\n'),
            badge: compact
                ? null
                : status == TripStatus.ongoing
                ? '여행 중'
                : departureLabel(item, today),
            actions: [
              IconButton(
                key: ValueKey('favorite-${item.id}'),
                tooltip: item.favorite ? '즐겨찾기 해제' : '즐겨찾기 추가',
                onPressed: onFavorite,
                icon: AnimatedSwitcher(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : Booklet.motion,
                  transitionBuilder: (child, animation) =>
                      ScaleTransition(scale: animation, child: child),
                  child: Icon(
                    item.favorite
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                    key: ValueKey(item.favorite),
                  ),
                ),
              ),
              IconButton(
                key: ValueKey('delete-${item.id}'),
                tooltip: '여행 삭제',
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
