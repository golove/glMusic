import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/app_theme.dart';
import '../models/music.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';

class PlayerBar extends StatefulWidget {
  const PlayerBar({super.key});

  @override
  State<PlayerBar> createState() => _PlayerBarState();
}

class _PlayerBarState extends State<PlayerBar> {
  bool _isHoveringCover = false;
  bool _isHoveringSlider = false;

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final theme = context.watch<ThemeProvider>();
    final song = player.currentSong;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Container(
        height: 76,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.48),
              blurRadius: 32,
              offset: const Offset(0, 12),
            ),
            BoxShadow(
              color: theme.primaryColor.withValues(alpha: 0.08),
              blurRadius: 24,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    const Color(0xFF1A1C26).withValues(alpha: 0.86),
                    const Color(0xFF12131A).withValues(alpha: 0.90),
                  ],
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.11),
                  width: 0.8,
                ),
              ),
              child: Row(
                children: [
                  // LEFT ZONE: Track Artwork + Meta + Like
                  SizedBox(
                    width: 265,
                    child: _buildTrackInfo(player, theme, song),
                  ),

                  // CENTER ZONE: Transport Controls + Precision Scrubber
                  Expanded(
                    child: _buildCenterConsole(player, theme, song),
                  ),

                  // RIGHT ZONE: Quality + Lyrics + Queue + Volume
                  SizedBox(
                    width: 248,
                    child: _buildRightControls(context, player, theme),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTrackInfo(PlayerProvider player, ThemeProvider theme, Song? song) {
    if (song == null) {
      return Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
            ),
            child: Icon(
              Icons.album_rounded,
              color: Colors.white.withValues(alpha: 0.25),
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          const Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '准备就绪',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              SizedBox(height: 2),
              Text(
                '挑一首喜欢的旋律吧',
                style: TextStyle(
                  color: AppColors.textSubtle,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ],
      );
    }

    final isLiked = player.likedSongIds.contains(song.id);

    return Row(
      children: [
        // Album Cover with hover lyrics expand hint
        MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _isHoveringCover = true),
          onExit: (_) => setState(() => _isHoveringCover = false),
          child: GestureDetector(
            onTap: () => player.toggleLyrics(),
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.4),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    song.album.picUrl.isNotEmpty
                        ? CachedNetworkImage(
                            imageUrl: song.album.picUrl,
                            fit: BoxFit.cover,
                            errorWidget: (_, _, _) => _albumArtPlaceholder(),
                          )
                        : _albumArtPlaceholder(),
                    AnimatedOpacity(
                      duration: const Duration(milliseconds: 160),
                      opacity: _isHoveringCover ? 1.0 : 0.0,
                      child: Container(
                        color: Colors.black.withValues(alpha: 0.52),
                        child: const Icon(
                          Icons.open_in_full_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

        const SizedBox(width: 12),

        // Title & Artist
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                song.name,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.1,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 3),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () {
                    if (song.artists.isNotEmpty) {
                      final a = song.artists[0];
                      player.navigateTo('artistDetail', id: a.id, meta: a);
                    }
                  },
                  child: Text(
                    song.artistText,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 11.5,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ),

        // Like Heart Button
        IconButton(
          icon: Icon(
            isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            size: 18,
            color: isLiked ? theme.primaryColor : AppColors.textMuted,
          ),
          onPressed: () => player.toggleLike(song),
          tooltip: isLiked ? '取消喜欢' : '喜欢',
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
        ),
      ],
    );
  }

  Widget _buildCenterConsole(PlayerProvider player, ThemeProvider theme, Song? song) {
    final curMs = player.currentPosition.inMilliseconds;
    final totalMs = player.totalDuration.inMilliseconds > 0
        ? player.totalDuration.inMilliseconds
        : (song != null && song.duration > 0 ? song.duration : 1);
    final sliderValue = song == null ? 0.0 : (curMs / totalMs).clamp(0.0, 1.0);

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Playback Controls Row
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _ControlIconButton(
              icon: Icons.shuffle_rounded,
              size: 16,
              color: player.isShuffled ? theme.primaryColor : AppColors.textMuted,
              tooltip: '随机播放',
              onTap: player.toggleShuffle,
            ),
            const SizedBox(width: 8),
            _ControlIconButton(
              icon: Icons.skip_previous_rounded,
              size: 24,
              color: Colors.white.withValues(alpha: 0.9),
              tooltip: '上一首',
              onTap: player.previous,
            ),
            const SizedBox(width: 10),

            // High-Contrast Crisp Play / Pause Focal Button
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: player.togglePlayPause,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.white.withValues(alpha: 0.22),
                        blurRadius: 12,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: player.isLoading
                      ? SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(theme.primaryColor),
                          ),
                        )
                      : Icon(
                          player.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                          size: 21,
                          color: const Color(0xFF0A0A0E),
                        ),
                ),
              ),
            ),

            const SizedBox(width: 10),
            _ControlIconButton(
              icon: Icons.skip_next_rounded,
              size: 24,
              color: Colors.white.withValues(alpha: 0.9),
              tooltip: '下一首',
              onTap: player.next,
            ),
            const SizedBox(width: 8),
            _ControlIconButton(
              icon: player.repeatMode == PlayRepeatMode.one
                  ? Icons.repeat_one_rounded
                  : Icons.repeat_rounded,
              size: 16,
              color: player.repeatMode != PlayRepeatMode.off
                  ? theme.primaryColor
                  : AppColors.textMuted,
              tooltip: player.repeatMode.label,
              onTap: player.cycleRepeat,
            ),
          ],
        ),

        const SizedBox(height: 5),

        // Warning or Precision Scrubber Bar
        if (player.playbackErrorMessage != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.info_outline_rounded, color: Colors.amberAccent, size: 13),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    player.playbackErrorMessage!,
                    style: const TextStyle(
                      color: Colors.amberAccent,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          )
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Row(
              children: [
                SizedBox(
                  width: 34,
                  child: Text(
                    song == null ? '--:--' : _formatDuration(player.currentPosition),
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      color: AppColors.textSubtle,
                      fontSize: 10.5,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: MouseRegion(
                    onEnter: (_) => setState(() => _isHoveringSlider = true),
                    onExit: (_) => setState(() => _isHoveringSlider = false),
                    child: SizedBox(
                      height: 14,
                      child: SliderTheme(
                        data: SliderThemeData(
                          trackHeight: _isHoveringSlider ? 3.8 : 2.6,
                          thumbShape: RoundSliderThumbShape(
                            enabledThumbRadius: _isHoveringSlider ? 5.0 : 0.0,
                          ),
                          overlayShape: const RoundSliderOverlayShape(overlayRadius: 9),
                          activeTrackColor: _isHoveringSlider
                              ? theme.primaryColor
                              : Colors.white.withValues(alpha: 0.85),
                          inactiveTrackColor: Colors.white.withValues(alpha: 0.14),
                          thumbColor: Colors.white,
                        ),
                        child: Slider(
                          value: sliderValue,
                          onChanged: song == null
                              ? null
                              : (val) {
                                  final targetMs = (val * totalMs).round();
                                  player.seek(Duration(milliseconds: targetMs));
                                },
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: 34,
                  child: Text(
                    song == null
                        ? '--:--'
                        : _formatDuration(
                            player.totalDuration.inMilliseconds > 0
                                ? player.totalDuration
                                : Duration(milliseconds: song.duration),
                          ),
                    style: const TextStyle(
                      color: AppColors.textSubtle,
                      fontSize: 10.5,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildRightControls(
    BuildContext context,
    PlayerProvider player,
    ThemeProvider theme,
  ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        // Sound Quality Glass Pill
        PopupMenuButton<SoundQuality>(
          tooltip: '音质设置',
          offset: const Offset(0, -195),
          color: AppColors.surfaceElevated,
          elevation: 16,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: AppColors.borderLight, width: 0.8),
          ),
          onSelected: (quality) => player.setSoundQuality(quality),
          itemBuilder: (ctx) => SoundQuality.values.map((q) {
            final isSelected = q == player.soundQuality;
            return PopupMenuItem(
              value: q,
              height: 40,
              child: Row(
                children: [
                  Text(
                    q.label,
                    style: TextStyle(
                      color: isSelected ? theme.primaryColor : AppColors.textPrimary,
                      fontSize: 13,
                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                  const Spacer(),
                  if (isSelected)
                    Icon(Icons.check_rounded, size: 16, color: theme.primaryColor),
                ],
              ),
            );
          }).toList(),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.09),
                width: 0.6,
              ),
            ),
            child: Text(
              player.soundQuality.label,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),

        const SizedBox(width: 6),

        // Lyrics Toggle
        _ControlIconButton(
          icon: Icons.lyrics_outlined,
          size: 19,
          color: player.isShowingLyrics ? theme.primaryColor : AppColors.textMuted,
          tooltip: '沉浸歌词 (⌘L)',
          onTap: () => player.toggleLyrics(),
        ),

        // Play Queue Toggle
        _ControlIconButton(
          icon: Icons.queue_music_rounded,
          size: 20,
          color: player.isShowingQueue ? theme.primaryColor : AppColors.textMuted,
          tooltip: '待播清单',
          onTap: () => player.toggleQueue(),
        ),

        const SizedBox(width: 4),

        // Mute Toggle
        _ControlIconButton(
          icon: player.isMuted
              ? Icons.volume_off_rounded
              : player.volume < 0.5
                  ? Icons.volume_down_rounded
                  : Icons.volume_up_rounded,
          size: 18,
          color: player.isMuted ? AppColors.textSubtle : AppColors.textSecondary,
          tooltip: player.isMuted ? '取消静音' : '静音',
          onTap: player.toggleMute,
        ),

        // Compact Volume Slider
        SizedBox(
          width: 72,
          child: SliderTheme(
            data: SliderThemeData(
              trackHeight: 2.8,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 4.2),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 9),
              activeTrackColor: Colors.white.withValues(alpha: 0.78),
              inactiveTrackColor: Colors.white.withValues(alpha: 0.14),
              thumbColor: Colors.white,
            ),
            child: Slider(
              value: player.volume,
              onChanged: (vol) => player.setVolume(vol),
            ),
          ),
        ),
      ],
    );
  }

  Widget _albumArtPlaceholder() {
    return Container(
      width: 48,
      height: 48,
      color: Colors.white.withValues(alpha: 0.06),
      child: const Icon(Icons.music_note_rounded, color: Colors.white24, size: 22),
    );
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '$m:${s < 10 ? '0' : ''}$s';
  }
}

class _ControlIconButton extends StatefulWidget {
  final IconData icon;
  final double size;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;

  const _ControlIconButton({
    required this.icon,
    required this.size,
    required this.color,
    required this.tooltip,
    required this.onTap,
  });

  @override
  State<_ControlIconButton> createState() => _ControlIconButtonState();
}

class _ControlIconButtonState extends State<_ControlIconButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _hover ? Colors.white.withValues(alpha: 0.08) : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              widget.icon,
              size: widget.size,
              color: _hover ? Colors.white : widget.color,
            ),
          ),
        ),
      ),
    );
  }
}
