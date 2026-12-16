import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/app_theme.dart';
import '../models/music.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';

class LyricsOverlay extends StatefulWidget {
  const LyricsOverlay({super.key});

  @override
  State<LyricsOverlay> createState() => _LyricsOverlayState();
}

class _LyricsOverlayState extends State<LyricsOverlay> {
  final ScrollController _scrollController = ScrollController();
  int _lastIndex = -1;
  bool _isUserScrolling = false;
  Timer? _resumeScrollTimer;

  @override
  void dispose() {
    _resumeScrollTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToActiveLine(int index, int total) {
    if (_isUserScrolling || index == _lastIndex || !_scrollController.hasClients || index < 0) return;
    _lastIndex = index;

    const itemHeight = 78.0;
    final targetOffset = (index * itemHeight) - 180.0;
    final clamped = targetOffset.clamp(0.0, _scrollController.position.maxScrollExtent);

    _scrollController.animateTo(
      clamped,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final theme = context.watch<ThemeProvider>();
    final song = player.currentSong;

    if (!player.isShowingLyrics || song == null) {
      return const SizedBox.shrink();
    }

    _scrollToActiveLine(player.currentLyricIndex, player.lyrics.length);

    final isLiked = player.likedSongIds.contains(song.id);
    final curMs = player.currentPosition.inMilliseconds;
    final totalMs = player.totalDuration.inMilliseconds > 0
        ? player.totalDuration.inMilliseconds
        : (song.duration > 0 ? song.duration : 1);
    final sliderValue = (curMs / totalMs).clamp(0.0, 1.0);

    return Positioned.fill(
      child: Material(
        color: Colors.transparent,
        child: Stack(
          children: [
            // 1. Deep Atmospheric Blurred Album Art Backdrop
            if (song.album.picUrl.isNotEmpty)
              Positioned.fill(
                child: CachedNetworkImage(
                  imageUrl: song.album.picUrl,
                  fit: BoxFit.cover,
                ),
              ),
            Positioned.fill(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 85, sigmaY: 85),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        const Color(0xFF0A0A0E).withValues(alpha: 0.72),
                        const Color(0xFF09090D).withValues(alpha: 0.84),
                        theme.currentTheme.ambientDeep.withValues(alpha: 0.78),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // 2. Top Floating Controls (Translation Toggle + Dismiss)
            Positioned(
              top: 32,
              right: 32,
              child: Row(
                children: [
                  _GlassPillButton(
                    label: '译',
                    isActive: player.showTranslation,
                    accent: theme.primaryColor,
                    tooltip: '切换双语翻译',
                    onTap: () => player.toggleTranslation(),
                  ),
                  const SizedBox(width: 12),
                  Tooltip(
                    message: '退出沉浸歌词 (Esc)',
                    child: InkWell(
                      onTap: () => player.toggleLyrics(false),
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.12),
                            width: 0.8,
                          ),
                        ),
                        child: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // 3. Main Split Theater Stage
            Positioned.fill(
              top: 56,
              bottom: 36,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 68),
                child: Row(
                  children: [
                    // LEFT STAGE: Floating Cover + Metadata + Integrated Transport
                    SizedBox(
                      width: 340,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Dynamic Scaling Artwork
                          Center(
                            child: AnimatedScale(
                              scale: player.isPlaying ? 1.0 : 0.93,
                              duration: const Duration(milliseconds: 420),
                              curve: Curves.easeOutCubic,
                              child: Container(
                                width: 310,
                                height: 310,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(22),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.58),
                                      blurRadius: 46,
                                      offset: const Offset(0, 22),
                                    ),
                                  ],
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(22),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      CachedNetworkImage(
                                        imageUrl: song.album.picUrl,
                                        fit: BoxFit.cover,
                                        errorWidget: (_, _, _) => Container(
                                          color: Colors.white10,
                                          child: const Icon(
                                            Icons.music_note_rounded,
                                            size: 80,
                                            color: Colors.white24,
                                          ),
                                        ),
                                      ),
                                      Container(
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(22),
                                          border: Border.all(
                                            color: Colors.white.withValues(alpha: 0.14),
                                            width: 0.8,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(height: 28),

                          // Title + Like Row
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      song.name,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 22,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.2,
                                        height: 1.2,
                                      ),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Flexible(
                                          child: MouseRegion(
                                            cursor: SystemMouseCursors.click,
                                            child: GestureDetector(
                                              onTap: () {
                                                if (song.artists.isNotEmpty) {
                                                  final a = song.artists[0];
                                                  player.toggleLyrics(false);
                                                  player.navigateTo('artistDetail', id: a.id, meta: a);
                                                }
                                              },
                                              child: Text(
                                                song.artistText,
                                                style: TextStyle(
                                                  color: Colors.white.withValues(alpha: 0.72),
                                                  fontSize: 14.5,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ),
                                        ),
                                        if (song.album.name.isNotEmpty) ...[
                                          Text(
                                            '  ·  ',
                                            style: TextStyle(
                                              color: Colors.white.withValues(alpha: 0.35),
                                              fontSize: 13,
                                            ),
                                          ),
                                          Flexible(
                                            child: MouseRegion(
                                              cursor: SystemMouseCursors.click,
                                              child: GestureDetector(
                                                onTap: () {
                                                  player.toggleLyrics(false);
                                                  player.navigateTo(
                                                    'albumDetail',
                                                    id: song.album.id,
                                                    meta: song.album,
                                                  );
                                                },
                                                child: Text(
                                                  song.album.name,
                                                  style: TextStyle(
                                                    color: Colors.white.withValues(alpha: 0.48),
                                                    fontSize: 13,
                                                  ),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: Icon(
                                  isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                                  color: isLiked ? theme.primaryColor : Colors.white54,
                                  size: 22,
                                ),
                                onPressed: () => player.toggleLike(song),
                                tooltip: isLiked ? '取消喜欢' : '喜欢',
                              ),
                            ],
                          ),

                          const SizedBox(height: 18),

                          // Integrated Scrubber
                          SliderTheme(
                            data: SliderThemeData(
                              trackHeight: 3.5,
                              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                              overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
                              activeTrackColor: Colors.white.withValues(alpha: 0.9),
                              inactiveTrackColor: Colors.white.withValues(alpha: 0.18),
                              thumbColor: Colors.white,
                            ),
                            child: Slider(
                              value: sliderValue,
                              onChanged: (val) {
                                final targetMs = (val * totalMs).round();
                                player.seek(Duration(milliseconds: targetMs));
                              },
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  _formatDuration(player.currentPosition),
                                  style: const TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 11,
                                    fontFeatures: [FontFeature.tabularFigures()],
                                  ),
                                ),
                                Text(
                                  _formatDuration(
                                    player.totalDuration.inMilliseconds > 0
                                        ? player.totalDuration
                                        : Duration(milliseconds: song.duration),
                                  ),
                                  style: const TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 11,
                                    fontFeatures: [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 10),

                          // Integrated Transport Controls
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              IconButton(
                                icon: Icon(
                                  Icons.shuffle_rounded,
                                  size: 19,
                                  color: player.isShuffled ? theme.primaryColor : Colors.white54,
                                ),
                                onPressed: player.toggleShuffle,
                              ),
                              const SizedBox(width: 8),
                              IconButton(
                                icon: const Icon(
                                  Icons.skip_previous_rounded,
                                  size: 30,
                                  color: Colors.white,
                                ),
                                onPressed: player.previous,
                              ),
                              const SizedBox(width: 14),
                              GestureDetector(
                                onTap: player.togglePlayPause,
                                child: MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: Container(
                                    width: 48,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.white,
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(alpha: 0.35),
                                          blurRadius: 16,
                                          offset: const Offset(0, 4),
                                        ),
                                      ],
                                    ),
                                    child: Icon(
                                      player.isPlaying
                                          ? Icons.pause_rounded
                                          : Icons.play_arrow_rounded,
                                      color: const Color(0xFF0A0A0E),
                                      size: 28,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              IconButton(
                                icon: const Icon(
                                  Icons.skip_next_rounded,
                                  size: 30,
                                  color: Colors.white,
                                ),
                                onPressed: player.next,
                              ),
                              const SizedBox(width: 8),
                              IconButton(
                                icon: Icon(
                                  player.repeatMode == PlayRepeatMode.one
                                      ? Icons.repeat_one_rounded
                                      : Icons.repeat_rounded,
                                  size: 19,
                                  color: player.repeatMode != PlayRepeatMode.off
                                      ? theme.primaryColor
                                      : Colors.white54,
                                ),
                                onPressed: player.cycleRepeat,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(width: 68),

                    // RIGHT STAGE: Edge-Faded Synced Lyrics Stream
                    Expanded(
                      child: player.lyrics.isEmpty
                          ? const Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.music_note_rounded, size: 42, color: Colors.white24),
                                  SizedBox(height: 12),
                                  Text(
                                    '纯音乐或暂无歌词，静心聆听',
                                    style: TextStyle(color: AppColors.textMuted, fontSize: 16),
                                  ),
                                ],
                              ),
                            )
                          : ShaderMask(
                              shaderCallback: (bounds) => const LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  Colors.white,
                                  Colors.white,
                                  Colors.transparent,
                                ],
                                stops: [0.0, 0.14, 0.84, 1.0],
                              ).createShader(bounds),
                              blendMode: BlendMode.dstIn,
                              child: NotificationListener<ScrollNotification>(
                                onNotification: (notification) {
                                  if (notification is UserScrollNotification) {
                                    if (notification.direction != ScrollDirection.idle) {
                                      _isUserScrolling = true;
                                      _resumeScrollTimer?.cancel();
                                      _resumeScrollTimer = Timer(const Duration(seconds: 4), () {
                                        if (mounted) {
                                          setState(() => _isUserScrolling = false);
                                        }
                                      });
                                    }
                                  }
                                  return false;
                                },
                                child: ListView.builder(
                                  controller: _scrollController,
                                  padding: const EdgeInsets.symmetric(vertical: 220),
                                  itemCount: player.lyrics.length,
                                  itemBuilder: (ctx, index) {
                                    final line = player.lyrics[index];
                                    final isCurrent = index == player.currentLyricIndex;

                                    return _LyricLineTile(
                                      line: line,
                                      isCurrent: isCurrent,
                                      showTranslation: player.showTranslation,
                                      accent: theme.primaryColor,
                                      onTap: () {
                                        _isUserScrolling = false;
                                        _resumeScrollTimer?.cancel();
                                        player.seek(
                                          Duration(milliseconds: (line.time * 1000).toInt()),
                                        );
                                        _lastIndex = -1;
                                        _scrollToActiveLine(index, player.lyrics.length);
                                      },
                                    );
                                  },
                                ),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '$m:${s < 10 ? '0' : ''}$s';
  }
}

class _LyricLineTile extends StatefulWidget {
  final LyricLine line;
  final bool isCurrent;
  final bool showTranslation;
  final Color accent;
  final VoidCallback onTap;

  const _LyricLineTile({
    required this.line,
    required this.isCurrent,
    required this.showTranslation,
    required this.accent,
    required this.onTap,
  });

  @override
  State<_LyricLineTile> createState() => _LyricLineTileState();
}

class _LyricLineTileState extends State<_LyricLineTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 14),
          margin: const EdgeInsets.symmetric(vertical: 2),
          decoration: BoxDecoration(
            color: _hover ? Colors.white.withValues(alpha: 0.06) : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                style: TextStyle(
                  color: widget.isCurrent
                      ? Colors.white
                      : (_hover
                          ? Colors.white.withValues(alpha: 0.68)
                          : Colors.white.withValues(alpha: 0.30)),
                  fontSize: widget.isCurrent ? 27 : 19,
                  fontWeight: widget.isCurrent ? FontWeight.w700 : FontWeight.w500,
                  height: 1.35,
                  letterSpacing: widget.isCurrent ? -0.2 : 0.0,
                  shadows: widget.isCurrent
                      ? [
                          Shadow(
                            color: Colors.white.withValues(alpha: 0.28),
                            blurRadius: 20,
                          ),
                        ]
                      : null,
                ),
                child: Text(widget.line.text),
              ),
              if (widget.showTranslation &&
                  widget.line.translation != null &&
                  widget.line.translation!.isNotEmpty) ...[
                const SizedBox(height: 5),
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 280),
                  style: TextStyle(
                    color: widget.isCurrent
                        ? Colors.white.withValues(alpha: 0.78)
                        : Colors.white.withValues(alpha: 0.22),
                    fontSize: widget.isCurrent ? 16 : 13.5,
                    fontWeight: widget.isCurrent ? FontWeight.w500 : FontWeight.w400,
                  ),
                  child: Text(widget.line.translation!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _GlassPillButton extends StatelessWidget {
  final String label;
  final bool isActive;
  final Color accent;
  final String tooltip;
  final VoidCallback onTap;

  const _GlassPillButton({
    required this.label,
    required this.isActive,
    required this.accent,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          decoration: BoxDecoration(
            color: isActive ? accent.withValues(alpha: 0.26) : Colors.white.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isActive ? accent.withValues(alpha: 0.7) : Colors.white.withValues(alpha: 0.12),
              width: 0.9,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: isActive ? Colors.white : Colors.white70,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
