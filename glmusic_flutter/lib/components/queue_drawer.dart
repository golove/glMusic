import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/app_theme.dart';
import '../models/music.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';
import 'shared_ui.dart';
import '../l10n/app_strings.dart';
import '../providers/language_provider.dart';

/// Queue & History glass drawer ported from glMusic QueueView.swift.
class QueueDrawer extends StatefulWidget {
  const QueueDrawer({super.key});

  @override
  State<QueueDrawer> createState() => _QueueDrawerState();
}

class _QueueDrawerState extends State<QueueDrawer> {
  int _selectedTab = 0; // 0 = 待播清单, 1 = 播放历史

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final isShowing =
        context.select<PlayerProvider, bool>((p) => p.isShowingQueue);
    final player = context.read<PlayerProvider>();

    if (!isShowing) {
      return const SizedBox.shrink();
    }

    final queue = context.select<PlayerProvider, List<Song>>((p) => p.queue);
    final history =
        context.select<PlayerProvider, List<Song>>((p) => p.history);
    final currentSongId =
        context.select<PlayerProvider, int?>((p) => p.currentSong?.id);
    final isPlaying =
        context.select<PlayerProvider, bool>((p) => p.isPlaying);
    final accent =
        context.select<ThemeProvider, Color>((t) => t.primaryColor);

    return Positioned.fill(
      child: Stack(
        children: [
          // Click-outside dismiss barrier
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () => player.toggleQueue(false),
              child: const SizedBox.expand(),
            ),
          ),

          Positioned(
            top: 12,
            bottom: 98,
            right: 22,
            width: 356,
            child: Material(
              color: Colors.transparent,
              child: GlassSurface(
                borderRadius: 20,
                blurSigma: 32,
                tintColor: AppColors.surfaceElevated.withValues(alpha: 0.92),
                child: Column(
                  children: [
                    // Segmented Tab Header
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 10, 12),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _TabPill(
                                  label: S.queueTab(queue.length),
                                  selected: _selectedTab == 0,
                                  accent: accent,
                                  onTap: () => setState(() => _selectedTab = 0),
                                ),
                                _TabPill(
                                  label: S.historyTab(history.length),
                                  selected: _selectedTab == 1,
                                  accent: accent,
                                  onTap: () => setState(() => _selectedTab = 1),
                                ),
                              ],
                            ),
                          ),
                          const Spacer(),
                          if ((_selectedTab == 0 && queue.isNotEmpty) ||
                              (_selectedTab == 1 && history.isNotEmpty))
                            TextButton(
                              onPressed: () {
                                if (_selectedTab == 0) {
                                  player.clearQueue();
                                } else {
                                  player.clearHistory();
                                }
                              },
                              style: TextButton.styleFrom(
                                foregroundColor: accent,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: Text(
                                S.clear,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          IconButton(
                            icon: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: AppColors.textMuted,
                            ),
                            onPressed: () => player.toggleQueue(false),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 28,
                              minHeight: 28,
                            ),
                          ),
                        ],
                      ),
                    ),

                    Divider(color: AppColors.borderSubtle, height: 1),

                    Expanded(
                      child: _selectedTab == 0
                          ? _buildQueueList(
                              player: player,
                              queue: queue,
                              currentSongId: currentSongId,
                              isPlaying: isPlaying,
                              accent: accent,
                            )
                          : _buildHistoryList(
                              player: player,
                              history: history,
                              currentSongId: currentSongId,
                              isPlaying: isPlaying,
                              accent: accent,
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQueueList({
    required PlayerProvider player,
    required List<Song> queue,
    required int? currentSongId,
    required bool isPlaying,
    required Color accent,
  }) {
    if (queue.isEmpty) {
      return ContentStateView(
        icon: Icons.queue_music_rounded,
        title: S.queueEmpty,
        subtitle: S.queueEmptyHint,
      );
    }

    return ReorderableListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      buildDefaultDragHandles: false,
      itemCount: queue.length,
      onReorderItem: player.reorderQueue,
      itemBuilder: (ctx, index) {
        final song = queue[index];
        final isCurrent = currentSongId == song.id;

        return Container(
          key: ValueKey('queue_${song.id}_$index'),
          margin: const EdgeInsets.symmetric(vertical: 2),
          decoration: BoxDecoration(
            color: isCurrent
                ? accent.withValues(alpha: 0.14)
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
                  CoverImage(
                    url: song.album.picUrl,
                    size: 36,
                    borderRadius: 6,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (isCurrent) ...[
                              EqualizerIndicator(
                                isPlaying: isPlaying,
                                color: accent,
                                size: 12,
                              ),
                              const SizedBox(width: 5),
                            ],
                            Expanded(
                              child: Text(
                                song.name,
                                style: TextStyle(
                                  color: isCurrent
                                      ? accent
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
                          style: TextStyle(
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
                    style: TextStyle(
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
                    tooltip: S.remove,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 22,
                      minHeight: 22,
                    ),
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
    );
  }

  Widget _buildHistoryList({
    required PlayerProvider player,
    required List<Song> history,
    required int? currentSongId,
    required bool isPlaying,
    required Color accent,
  }) {
    if (history.isEmpty) {
      return ContentStateView(
        icon: Icons.history_rounded,
        title: S.noPlayHistory,
        subtitle: S.noPlayHistoryHint,
      );
    }

    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
            itemCount: history.length,
            itemBuilder: (ctx, index) {
              final song = history[index];
              final isCurrent = currentSongId == song.id;

              return Container(
                margin: const EdgeInsets.symmetric(vertical: 2),
                decoration: BoxDecoration(
                  color: isCurrent
                      ? accent.withValues(alpha: 0.14)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => player.playSong(song, newQueue: history, index: index),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    child: Row(
                      children: [
                        CoverImage(
                          url: song.album.picUrl,
                          size: 36,
                          borderRadius: 6,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  if (isCurrent) ...[
                                    EqualizerIndicator(
                                      isPlaying: isPlaying,
                                      color: accent,
                                      size: 12,
                                    ),
                                    const SizedBox(width: 5),
                                  ],
                                  Expanded(
                                    child: Text(
                                      song.name,
                                      style: TextStyle(
                                        color: isCurrent
                                            ? accent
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
                                style: TextStyle(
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
                          style: TextStyle(
                            color: AppColors.textSubtle,
                            fontSize: 11,
                            fontFeatures: [FontFeature.tabularFigures()],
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
        Divider(color: AppColors.borderSubtle, height: 1),
        InkWell(
          onTap: () {
            player.toggleQueue(false);
            player.navigateTo('history');
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  S.viewAllHistory,
                  style: TextStyle(
                    color: accent,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 3),
                Icon(Icons.chevron_right_rounded, size: 15, color: accent),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _TabPill extends StatelessWidget {
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  const _TabPill({
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          decoration: BoxDecoration(
            color: selected ? accent : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : AppColors.textSecondary,
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}
