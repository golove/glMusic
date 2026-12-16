import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/app_theme.dart';
import '../models/music.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';

class SongRow extends StatefulWidget {
  final int index;
  final Song song;
  final List<Song> queue;
  final bool showAlbum;
  final bool showCover;

  const SongRow({
    super.key,
    required this.index,
    required this.song,
    required this.queue,
    this.showAlbum = true,
    this.showCover = true,
  });

  @override
  State<SongRow> createState() => _SongRowState();
}

class _SongRowState extends State<SongRow> {
  bool _isHovering = false;

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final theme = context.watch<ThemeProvider>();
    final isCurrent = player.currentSong?.id == widget.song.id;
    final isLiked = player.likedSongIds.contains(widget.song.id);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovering = true),
      onExit: (_) => setState(() => _isHovering = false),
      child: GestureDetector(
        onTap: () => player.playSong(widget.song, newQueue: widget.queue, index: widget.index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          margin: const EdgeInsets.symmetric(vertical: 1),
          decoration: BoxDecoration(
            color: isCurrent
                ? theme.primaryColor.withValues(alpha: 0.13)
                : (_isHovering ? Colors.white.withValues(alpha: 0.055) : Colors.transparent),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              // Track Index / Active Indicator / Hover Play Icon
              SizedBox(
                width: 34,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _buildLeading(player, theme, isCurrent),
                ),
              ),

              const SizedBox(width: 4),

              // Cover Thumbnail (Optional)
              if (widget.showCover) ...[
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.08),
                      width: 0.6,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6.5),
                    child: CachedNetworkImage(
                      imageUrl: widget.song.album.picUrl,
                      width: 40,
                      height: 40,
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) => Container(
                        color: AppColors.surfaceElevated,
                        child: const Icon(Icons.music_note_rounded, size: 16, color: Colors.white24),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
              ],

              // Song Title
              Expanded(
                flex: 5,
                child: Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Text(
                    widget.song.name,
                    style: TextStyle(
                      color: isCurrent ? theme.primaryColor : AppColors.textPrimary,
                      fontSize: 13.5,
                      fontWeight: isCurrent ? FontWeight.w600 : FontWeight.w500,
                      letterSpacing: 0.05,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),

              // Artist Name (Clickable)
              Expanded(
                flex: 3,
                child: Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () {
                        if (widget.song.artists.isNotEmpty) {
                          final artist = widget.song.artists[0];
                          player.navigateTo('artistDetail', id: artist.id, meta: artist);
                        }
                      },
                      child: Text(
                        widget.song.artistText,
                        style: TextStyle(
                          color: _isHovering ? AppColors.textSecondary : AppColors.textMuted,
                          fontSize: 12.5,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
              ),

              // Album Name (Clickable)
              if (widget.showAlbum)
                Expanded(
                  flex: 4,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: () {
                          player.navigateTo(
                            'albumDetail',
                            id: widget.song.album.id,
                            meta: widget.song.album,
                          );
                        },
                        child: Text(
                          widget.song.album.name,
                          style: TextStyle(
                            color: _isHovering ? AppColors.textMuted : AppColors.textSubtle,
                            fontSize: 12.5,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                ),

              // Actions + Tabular Duration
              SizedBox(
                width: 96,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    // Like Heart
                    IconButton(
                      icon: Icon(
                        isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        size: 16,
                        color: isLiked
                            ? theme.primaryColor
                            : (_isHovering ? AppColors.textMuted : Colors.transparent),
                      ),
                      onPressed: () => player.toggleLike(widget.song),
                      tooltip: isLiked ? '取消喜欢' : '喜欢',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                    ),

                    const SizedBox(width: 2),

                    // Duration
                    SizedBox(
                      width: 38,
                      child: Text(
                        widget.song.durationText,
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          color: AppColors.textSubtle,
                          fontSize: 12,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),

                    const SizedBox(width: 4),

                    // Context Menu
                    _buildMoreMenu(player, theme),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLeading(PlayerProvider player, ThemeProvider theme, bool isCurrent) {
    if (isCurrent) {
      return Icon(
        player.isPlaying ? Icons.graphic_eq_rounded : Icons.pause_rounded,
        size: 17,
        color: theme.primaryColor,
      );
    }
    if (_isHovering) {
      return const Icon(
        Icons.play_arrow_rounded,
        size: 19,
        color: Colors.white,
      );
    }
    return Text(
      '${widget.index + 1}',
      style: const TextStyle(
        color: AppColors.textSubtle,
        fontSize: 12.5,
        fontFeatures: [FontFeature.tabularFigures()],
      ),
    );
  }

  Widget _buildMoreMenu(PlayerProvider player, ThemeProvider theme) {
    return PopupMenuButton<String>(
      tooltip: '更多选项',
      icon: Icon(
        Icons.more_horiz_rounded,
        size: 16,
        color: _isHovering ? AppColors.textSecondary : Colors.transparent,
      ),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
      color: AppColors.surfaceElevated,
      elevation: 16,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.borderLight, width: 0.8),
      ),
      onSelected: (val) {
        switch (val) {
          case 'play':
            player.playSong(widget.song, newQueue: widget.queue, index: widget.index);
            break;
          case 'next':
            player.playNext(widget.song);
            break;
          case 'queue':
            player.addToQueue(widget.song);
            break;
          case 'artist':
            if (widget.song.artists.isNotEmpty) {
              final a = widget.song.artists[0];
              player.navigateTo('artistDetail', id: a.id, meta: a);
            }
            break;
          case 'album':
            player.navigateTo('albumDetail', id: widget.song.album.id, meta: widget.song.album);
            break;
          case 'copy':
            Clipboard.setData(ClipboardData(text: '${widget.song.name} - ${widget.song.artistText}'));
            break;
        }
      },
      itemBuilder: (ctx) => [
        _menuItem('play', '立即播放', Icons.play_arrow_rounded),
        _menuItem('next', '下一首播放', Icons.playlist_play_rounded),
        _menuItem('queue', '加入待播清单', Icons.queue_music_rounded),
        const PopupMenuDivider(height: 1),
        _menuItem('artist', '查看艺人', Icons.person_outline_rounded),
        _menuItem('album', '查看专辑', Icons.album_outlined),
        const PopupMenuDivider(height: 1),
        _menuItem('copy', '复制歌曲信息', Icons.copy_rounded),
      ],
    );
  }

  PopupMenuItem<String> _menuItem(String value, String label, IconData icon) {
    return PopupMenuItem(
      value: value,
      height: 36,
      child: Row(
        children: [
          Icon(icon, size: 16, color: AppColors.textSecondary),
          const SizedBox(width: 10),
          Text(
            label,
            style: const TextStyle(color: AppColors.textPrimary, fontSize: 12.5),
          ),
        ],
      ),
    );
  }
}
