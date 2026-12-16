import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/app_theme.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';

class QueueDrawer extends StatelessWidget {
  const QueueDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final theme = context.watch<ThemeProvider>();

    if (!player.isShowingQueue) {
      return const SizedBox.shrink();
    }

    return Positioned(
      top: 12,
      bottom: 104,
      right: 20,
      width: 360,
      child: Material(
        color: Colors.transparent,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.52),
                blurRadius: 36,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 32, sigmaY: 32),
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated.withValues(alpha: 0.90),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: AppColors.borderLight,
                    width: 0.8,
                  ),
                ),
                child: Column(
                  children: [
                    // Header
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 16, 12, 12),
                      child: Row(
                        children: [
                          const Text(
                            '待播清单',
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.07),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${player.queue.length}',
                              style: const TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 11,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                          const Spacer(),
                          if (player.queue.isNotEmpty)
                            TextButton(
                              onPressed: () => player.clearQueue(),
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.textMuted,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: const Text('清空', style: TextStyle(fontSize: 12)),
                            ),
                          const SizedBox(width: 4),
                          IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18, color: AppColors.textMuted),
                            onPressed: () => player.toggleQueue(false),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                          ),
                        ],
                      ),
                    ),

                    const Divider(color: AppColors.borderSubtle, height: 1),

                    // Queue List with Cover Art & Reorderable Handles
                    Expanded(
                      child: player.queue.isEmpty
                          ? const Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.queue_music_rounded, size: 36, color: Colors.white24),
                                  SizedBox(height: 10),
                                  Text(
                                    '播放列表为空',
                                    style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                                  ),
                                ],
                              ),
                            )
                          : ReorderableListView.builder(
                              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                              buildDefaultDragHandles: false,
                              itemCount: player.queue.length,
                              // ignore: deprecated_member_use
                              onReorder: (oldIndex, newIndex) {
                                player.reorderQueue(oldIndex, newIndex);
                              },
                              itemBuilder: (ctx, index) {
                                final song = player.queue[index];
                                final isCurrent = player.currentSong?.id == song.id;

                                return Container(
                                  key: ValueKey('queue_${song.id}_$index'),
                                  margin: const EdgeInsets.symmetric(vertical: 2),
                                  decoration: BoxDecoration(
                                    color: isCurrent
                                        ? theme.primaryColor.withValues(alpha: 0.14)
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: () => player.playSong(song, index: index),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                      child: Row(
                                        children: [
                                          // Mini Cover Art
                                          ClipRRect(
                                            borderRadius: BorderRadius.circular(6),
                                            child: song.album.picUrl.isNotEmpty
                                                ? CachedNetworkImage(
                                                    imageUrl: song.album.picUrl,
                                                    width: 36,
                                                    height: 36,
                                                    fit: BoxFit.cover,
                                                    errorWidget: (_, _, _) => Container(
                                                      width: 36,
                                                      height: 36,
                                                      color: Colors.white10,
                                                    ),
                                                  )
                                                : Container(
                                                    width: 36,
                                                    height: 36,
                                                    color: Colors.white10,
                                                  ),
                                          ),
                                          const SizedBox(width: 10),
                                          // Title + Artist
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    if (isCurrent) ...[
                                                      Icon(
                                                        Icons.graphic_eq_rounded,
                                                        size: 13,
                                                        color: theme.primaryColor,
                                                      ),
                                                      const SizedBox(width: 4),
                                                    ],
                                                    Expanded(
                                                      child: Text(
                                                        song.name,
                                                        style: TextStyle(
                                                          color: isCurrent
                                                              ? theme.primaryColor
                                                              : AppColors.textPrimary,
                                                          fontSize: 13,
                                                          fontWeight: isCurrent
                                                              ? FontWeight.w600
                                                              : FontWeight.w500,
                                                        ),
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  song.artistText,
                                                  style: const TextStyle(
                                                    color: AppColors.textMuted,
                                                    fontSize: 11,
                                                  ),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            song.durationText,
                                            style: const TextStyle(
                                              color: AppColors.textSubtle,
                                              fontSize: 11,
                                              fontFeatures: [FontFeature.tabularFigures()],
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          IconButton(
                                            icon: const Icon(
                                              Icons.close_rounded,
                                              size: 14,
                                              color: Colors.white24,
                                            ),
                                            onPressed: () => player.removeFromQueue(index),
                                            tooltip: '移除',
                                            padding: EdgeInsets.zero,
                                            constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
                                          ),
                                          ReorderableDragStartListener(
                                            index: index,
                                            child: const MouseRegion(
                                              cursor: SystemMouseCursors.grab,
                                              child: Padding(
                                                padding: EdgeInsets.symmetric(horizontal: 2),
                                                child: Icon(
                                                  Icons.drag_indicator_rounded,
                                                  size: 16,
                                                  color: Colors.white24,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
