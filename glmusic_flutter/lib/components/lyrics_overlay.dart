import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';
import '../models/app_theme.dart';
import '../models/music.dart';
import '../providers/lyrics_style_provider.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';
import 'audio_quality_badge.dart';
import 'fluid_aura_background.dart';
import 'karaoke_lyric_line.dart';
import 'lyrics_style_popover.dart';
import 'player_bar.dart';
import 'shared_ui.dart';
import '../l10n/app_strings.dart';
import '../providers/language_provider.dart';

/// Immersive Apple Music-inspired Fullscreen Lyrics Theater ported from glMusic LyricsView.
class LyricsOverlay extends StatefulWidget {
  const LyricsOverlay({super.key});

  @override
  State<LyricsOverlay> createState() => _LyricsOverlayState();
}

class _LyricsOverlayState extends State<LyricsOverlay> {
  final ScrollController _scrollController = ScrollController();
  final LayerLink _styleLink = LayerLink();
  OverlayEntry? _stylePopover;

  final Map<int, GlobalKey> _lineKeys = {};
  int _lastScrolledSongId = -1;
  int _lastActiveIdx = -1;
  bool _isUserScrolling = false;
  Timer? _resumeTimer;

  @override
  void dispose() {
    _removeStylePopover();
    _resumeTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  void _toggleStylePopover() {
    if (_stylePopover != null) {
      _removeStylePopover();
    } else {
      final overlay = Overlay.of(context);
      _stylePopover = OverlayEntry(
        builder: (ctx) => Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _removeStylePopover,
                child: const SizedBox.expand(),
              ),
            ),
            CompositedTransformFollower(
              link: _styleLink,
              targetAnchor: Alignment.bottomRight,
              followerAnchor: Alignment.topRight,
              offset: const Offset(0, 10),
              child: const Material(
                color: Colors.transparent,
                child: LyricsStylePopover(),
              ),
            ),
          ],
        ),
      );
      overlay.insert(_stylePopover!);
    }
  }

  void _removeStylePopover() {
    _stylePopover?.remove();
    _stylePopover = null;
  }

  GlobalKey _keyForLine(int index) {
    return _lineKeys.putIfAbsent(index, () => GlobalKey());
  }

  void _scrollToLine(int index, {bool force = false}) {
    if ((!force && _isUserScrolling) || index < 0) return;
    if (!force && index == _lastActiveIdx) return;
    _lastActiveIdx = index;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final key = _lineKeys[index];
      final ctx = key?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOutCubic,
          alignment: 0.44,
        );
      } else if (_scrollController.hasClients) {
        final approxOffset = (index * 72.0 - 200.0)
            .clamp(0.0, _scrollController.position.maxScrollExtent);
        _scrollController.animateTo(
          approxOffset,
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final isShowing =
        context.select<PlayerProvider, bool>((p) => p.isShowingLyrics);
    final song = context.select<PlayerProvider, Song?>((p) => p.currentSong);
    final player = context.read<PlayerProvider>();

    // Lazy: build nothing while hidden (full theater + fluid aura are
    // expensive to keep in the tree at opacity 0).
    if (!isShowing) {
      if (_stylePopover != null) {
        WidgetsBinding.instance
            .addPostFrameCallback((_) => _removeStylePopover());
      }
      return const SizedBox.shrink();
    }
    if (!isShowing && _stylePopover != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _removeStylePopover());
    }

    if (song != null && song.id != _lastScrolledSongId) {
      _lastScrolledSongId = song.id;
      _lineKeys.clear();
      _lastActiveIdx = -1;
      _isUserScrolling = false;
    }

    return Positioned.fill(
      child: IgnorePointer(
        ignoring: !isShowing || song == null,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          opacity: isShowing && song != null ? 1.0 : 0.0,
          child: AnimatedSlide(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            offset: isShowing && song != null ? Offset.zero : const Offset(0, 0.04),
            child: song == null
                ? const SizedBox.shrink()
                : _buildTheaterBody(context, player, song, isShowing),
          ),
        ),
      ),
    );
  }

  Widget _buildTheaterBody(
    BuildContext context,
    PlayerProvider player,
    Song song,
    bool isShowing,
  ) {
    final isPlaying = context.select<PlayerProvider, bool>((p) => p.isPlaying);
    final lyrics =
        context.select<PlayerProvider, List<LyricLine>>((p) => p.lyrics);
    final isShuffled = context.select<PlayerProvider, bool>((p) => p.isShuffled);
    final repeatMode =
        context.select<PlayerProvider, PlayRepeatMode>((p) => p.repeatMode);
    final volume = context.select<PlayerProvider, double>((p) => p.volume);
    final isLiked = context.select<PlayerProvider, bool>(
      (p) => p.likedSongIds.contains(song.id),
    );
    final accent = context.select<ThemeProvider, Color>((t) => t.primaryColor);
    final style = context.watch<LyricsStyleProvider>();

    return Material(
      color: AppColors.canvas,
      child: Stack(
        children: [
          // 1. Dynamic Adaptive Fluid Aura Background
          Positioned.fill(
            child: FluidAuraBackground(
              songId: song.id,
              artworkUrl: song.album.picUrl,
              isPlaying: isPlaying,
              isActive: isShowing,
              isFluidMotionEnabled: style.isFluidMotionEnabled,
            ),
          ),

          // 2. Top Floating Bar
          Positioned(
            top: 24,
            left: 28,
            right: 28,
            child: Row(
              children: [
                Tooltip(
                  message: S.exitLyrics,
                  child: InkWell(
                    onTap: () {
                      _removeStylePopover();
                      player.toggleLyrics(false);
                    },
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: accent.withValues(alpha: 0.35),
                          width: 0.9,
                        ),
                      ),
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: accent,
                        size: 22,
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                CompositedTransformTarget(
                  link: _styleLink,
                  child: _TopGlassIconButton(
                    icon: Icons.text_fields_rounded,
                    tooltip: S.lyricsStyle,
                    isActive: _stylePopover != null,
                    accent: accent,
                    onTap: _toggleStylePopover,
                  ),
                ),
                const SizedBox(width: 10),
                _GlassPillButton(
                  label: S.translationBadge,
                  isActive: style.showTranslation,
                  accent: accent,
                  tooltip: S.toggleTranslation,
                  onTap: style.toggleTranslation,
                ),
                const SizedBox(width: 14),
                Icon(
                  volume == 0
                      ? CupertinoIcons.speaker_slash_fill
                      : CupertinoIcons.speaker_2_fill,
                  size: 16,
                  color: Colors.white.withValues(alpha: 0.85),
                ),
                SizedBox(
                  width: 88,
                  child: SliderTheme(
                    data: SliderThemeData(
                      trackHeight: 3.0,
                      thumbShape:
                          const RoundSliderThumbShape(enabledThumbRadius: 4.2),
                      overlayShape:
                          const RoundSliderOverlayShape(overlayRadius: 8),
                      activeTrackColor: Colors.white,
                      inactiveTrackColor: Colors.white.withValues(alpha: 0.25),
                      thumbColor: Colors.white,
                    ),
                    child: Slider(
                      value: volume,
                      onChanged: player.setVolume,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 3. Responsive Split Theater Stage
          Positioned.fill(
            top: 72,
            bottom: 24,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final w = constraints.maxWidth;
                final h = constraints.maxHeight;
                final coverSize = math
                    .min(h * 0.48, w * 0.31)
                    .clamp(220.0, 380.0);
                final rightWidth = math.min(w * 0.44, 680.0).clamp(360.0, 680.0);
                final gap = (w * 0.06).clamp(36.0, 88.0);

                return Center(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // LEFT STAGE
                      SizedBox(
                        width: coverSize,
                        child: _buildLeftArtSection(
                          player: player,
                          song: song,
                          coverSize: coverSize,
                          isPlaying: isPlaying,
                          isLiked: isLiked,
                          isShuffled: isShuffled,
                          repeatMode: repeatMode,
                          accent: accent,
                        ),
                      ),

                      SizedBox(width: gap),

                      // RIGHT STAGE
                      SizedBox(
                        width: rightWidth,
                        height: h,
                        child: _buildRightLyricsArea(
                          player: player,
                          lyrics: lyrics,
                          style: style,
                          viewportHeight: h,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLeftArtSection({
    required PlayerProvider player,
    required Song song,
    required double coverSize,
    required bool isPlaying,
    required bool isLiked,
    required bool isShuffled,
    required PlayRepeatMode repeatMode,
    required Color accent,
  }) {
    final radius = (coverSize * 0.06).clamp(16.0, 26.0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: AnimatedScale(
            scale: isPlaying ? 1.0 : 0.93,
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeOutCubic,
            child: Container(
              width: coverSize,
              height: coverSize,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.48),
                    blurRadius: 38,
                    offset: const Offset(0, 18),
                  ),
                ],
              ),
              child: CoverImage(
                url: song.album.picUrl,
                size: coverSize,
                borderRadius: radius,
              ),
            ),
          ),
        ),

        const SizedBox(height: 22),

        // Title + Like Row
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Text(
                song.name,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            PressableScale(
              child: IconButton(
              hoverColor: Colors.transparent,
              splashColor: Colors.transparent,
              highlightColor: Colors.transparent,
              icon: Icon(
                isLiked ? CupertinoIcons.heart_fill : CupertinoIcons.heart,
                color: isLiked ? accent : Colors.white60,
                size: 21,
              ),
              onPressed: () => player.toggleLike(song),
              tooltip: isLiked ? S.unlike : S.like,
              ),
            ),
          ],
        ),

        ArtistLinks(
          artists: song.artists,
          fallbackText: song.artistText,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.82),
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
          hoverStyle: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w600,
            decoration: TextDecoration.underline,
          ),
          onBeforeNavigate: () => player.toggleLyrics(false),
        ),

        if (song.album.name.isNotEmpty) ...[
          const SizedBox(height: 3),
          MouseRegion(
            cursor: song.album.id > 0
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
            child: GestureDetector(
              onTap: song.album.id > 0
                  ? () {
                      player.toggleLyrics(false);
                      player.navigateTo(
                        'albumDetail',
                        id: song.album.id,
                        title: song.album.name,
                        meta: song.album,
                      );
                    }
                  : null,
              child: Text(
                song.album.name,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.52),
                  fontSize: 12.5,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],

        const SizedBox(height: 12),

        // Quality Badge
        const AudioQualityBadge(compact: false),

        const SizedBox(height: 14),

        // Isolated Scrubber
        const PlaybackProgressBar(
          trackHeight: 4.0,
          showTimeLabels: true,
          activeColor: Colors.white,
          hoverActiveColor: Colors.white,
          inactiveColor: Color(0x3DFFFFFF),
        ),

        const SizedBox(height: 10),

        // Transport Controls
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            PressableScale(
              child: IconButton(
              hoverColor: Colors.transparent,
              splashColor: Colors.transparent,
              highlightColor: Colors.transparent,
              icon: Icon(
                CupertinoIcons.shuffle,
                size: 19,
                color: isShuffled ? accent : Colors.white60,
              ),
              onPressed: player.toggleShuffle,
              ),
            ),
            SkipIconButton(
              forward: false,
              size: 30,
              color: Colors.white,
              tooltip: S.previousTrack,
              onTap: player.previous,
            ),
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: player.togglePlayPause,
                child: PressableScale(
                  child: Container(
                  width: 54,
                  height: 54,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.transparent,
                  ),
                  child: PlayPauseIcon(
                    isPlaying: isPlaying,
                    size: 46,
                    color: Colors.white,
                  ),
                  ),
                ),
              ),
            ),
            SkipIconButton(
              forward: true,
              size: 30,
              color: Colors.white,
              tooltip: S.nextTrack,
              onTap: player.next,
            ),
            PressableScale(
              child: IconButton(
              hoverColor: Colors.transparent,
              splashColor: Colors.transparent,
              highlightColor: Colors.transparent,
              icon: Icon(
                repeatMode == PlayRepeatMode.one
                    ? CupertinoIcons.repeat_1
                    : CupertinoIcons.repeat,
                size: 19,
                color: repeatMode != PlayRepeatMode.off ? accent : Colors.white60,
              ),
              onPressed: player.cycleRepeat,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRightLyricsArea({
    required PlayerProvider player,
    required List<LyricLine> lyrics,
    required LyricsStyleProvider style,
    required double viewportHeight,
  }) {
    if (lyrics.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.music_note_rounded, size: 42, color: Colors.white24),
            SizedBox(height: 12),
            Text(
              S.instrumentalOrNoLyrics,
              style: TextStyle(color: AppColors.textMuted, fontSize: 16),
            ),
          ],
        ),
      );
    }

    final verticalInset = math.max(120.0, (viewportHeight - 80) / 2);

    return ValueListenableBuilder<int>(
      valueListenable: player.currentLyricIndexNotifier,
      builder: (context, activeIndex, _) {
        _scrollToLine(activeIndex);

        return Stack(
          alignment: Alignment.bottomRight,
          children: [
            ShaderMask(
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
                  if (notification is UserScrollNotification &&
                      notification.direction != ScrollDirection.idle) {
                    if (!_isUserScrolling) {
                      setState(() => _isUserScrolling = true);
                    }
                    _resumeTimer?.cancel();
                    _resumeTimer = Timer(const Duration(seconds: 4), () {
                      if (mounted) {
                        setState(() => _isUserScrolling = false);
                        _scrollToLine(activeIndex, force: true);
                      }
                    });
                  }
                  return false;
                },
                child: SingleChildScrollView(
                  controller: _scrollController,
                  padding: EdgeInsets.symmetric(vertical: verticalInset),
                  child: Column(
                    crossAxisAlignment: style.alignment.crossAxisAlignment,
                    children: [
                      for (int index = 0; index < lyrics.length; index++)
                        Padding(
                          key: _keyForLine(index),
                          padding: EdgeInsets.only(
                            bottom: style.fontSize.lineSpacing,
                          ),
                          child: _LyricLineRow(
                            line: lyrics[index],
                            isActive: index == activeIndex,
                            style: style,
                            onTap: () {
                              _resumeTimer?.cancel();
                              setState(() => _isUserScrolling = false);
                              player.seek(
                                Duration(
                                  milliseconds:
                                      (lyrics[index].time * 1000).round(),
                                ),
                              );
                              _scrollToLine(index, force: true);
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),

            // Floating "回到正在播放" capsule when user manually scrolled
            AnimatedOpacity(
              duration: const Duration(milliseconds: 200),
              opacity: _isUserScrolling ? 1.0 : 0.0,
              child: IgnorePointer(
                ignoring: !_isUserScrolling,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16, right: 12),
                  child: GestureDetector(
                    onTap: () {
                      _resumeTimer?.cancel();
                      setState(() => _isUserScrolling = false);
                      _scrollToLine(activeIndex, force: true);
                    },
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GlassSurface(
                        borderRadius: 99,
                        blurSigma: 20,
                        tintColor: Colors.black.withValues(alpha: 0.45),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 7,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.vertical_align_center_rounded,
                              size: 13,
                              color: Colors.white,
                            ),
                            SizedBox(width: 6),
                            Text(
                              S.backToNowPlaying,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _LyricLineRow extends StatefulWidget {
  final LyricLine line;
  final bool isActive;
  final LyricsStyleProvider style;
  final VoidCallback onTap;

  const _LyricLineRow({
    required this.line,
    required this.isActive,
    required this.style,
    required this.onTap,
  });

  @override
  State<_LyricLineRow> createState() => _LyricLineRowState();
}

class _LyricLineRowState extends State<_LyricLineRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final fontSize = widget.style.fontSize;
    final align = widget.style.alignment;
    final inactiveOpacity = widget.style.isDepthBlurEnabled ? 0.30 : 0.46;
    final inactiveColor = _hover
        ? Colors.white.withValues(alpha: 0.85)
        : Colors.white.withValues(alpha: inactiveOpacity);

    final mainStyle = TextStyle(
      fontSize: widget.isActive ? fontSize.activeSize : fontSize.inactiveSize,
      fontWeight: widget.isActive ? FontWeight.w700 : FontWeight.w500,
      height: 1.32,
      letterSpacing: widget.isActive ? -0.2 : 0.0,
    );

    final softGradient = context.select<ThemeProvider, LinearGradient>(
      (t) => t.currentTheme.lyricSoftGradient,
    );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color:
                _hover ? Colors.white.withValues(alpha: 0.06) : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: align.crossAxisAlignment,
            children: [
              if (widget.isActive &&
                  widget.style.animationMode == LyricsAnimationMode.karaoke)
                ActiveKaraokeLyricLine(
                  line: widget.line,
                  style: mainStyle,
                  textAlign: align.textAlign,
                  inactiveColor: inactiveColor,
                )
              else if (widget.isActive)
                ShaderMask(
                  blendMode: BlendMode.srcIn,
                  shaderCallback: (bounds) => softGradient.createShader(bounds),
                  child: Text(
                    widget.line.text,
                    textAlign: align.textAlign,
                    style: mainStyle.copyWith(color: Colors.white),
                  ),
                )
              else
                Text(
                  widget.line.text,
                  textAlign: align.textAlign,
                  style: mainStyle.copyWith(color: inactiveColor),
                ),

              if (widget.style.showTranslation &&
                  widget.line.translation != null &&
                  widget.line.translation!.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(
                  widget.line.translation!,
                  textAlign: align.textAlign,
                  style: TextStyle(
                    color: widget.isActive
                        ? Colors.white.withValues(alpha: 0.84)
                        : (_hover
                            ? Colors.white.withValues(alpha: 0.65)
                            : Colors.white.withValues(
                                alpha: inactiveOpacity * 0.78)),
                    fontSize: widget.isActive
                        ? fontSize.activeTransSize
                        : fontSize.inactiveTransSize,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TopGlassIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool isActive;
  final Color accent;
  final VoidCallback onTap;

  const _TopGlassIconButton({
    required this.icon,
    required this.tooltip,
    required this.isActive,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: isActive
                ? accent.withValues(alpha: 0.25)
                : Colors.white.withValues(alpha: 0.10),
            shape: BoxShape.circle,
            border: Border.all(
              color: isActive
                  ? accent.withValues(alpha: 0.7)
                  : Colors.white.withValues(alpha: 0.14),
              width: 0.8,
            ),
          ),
          child: Icon(
            icon,
            size: 17,
            color: isActive ? Colors.white : Colors.white.withValues(alpha: 0.86),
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
    context.watch<LanguageProvider>();
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6.5),
          decoration: BoxDecoration(
            color: isActive
                ? accent.withValues(alpha: 0.26)
                : Colors.white.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isActive
                  ? accent.withValues(alpha: 0.7)
                  : Colors.white.withValues(alpha: 0.14),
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
