import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/app_theme.dart';
import '../models/music.dart';
import '../providers/player_provider.dart';
import '../providers/sleep_timer_provider.dart';
import '../providers/theme_provider.dart';
import 'audio_quality_badge.dart';
import 'shared_ui.dart';
import '../l10n/app_strings.dart';
import '../providers/language_provider.dart';

/// Isolated scrubber bar listening ONLY to [positionNotifier] & [durationNotifier].
class PlaybackProgressBar extends StatefulWidget {
  final double trackHeight;
  final bool showTimeLabels;
  final Color activeColor;
  final Color? hoverActiveColor;
  final Color inactiveColor;
  final double labelFontSize;

  const PlaybackProgressBar({
    super.key,
    this.trackHeight = 3.2,
    this.showTimeLabels = true,
    this.activeColor = Colors.white,
    this.hoverActiveColor,
    this.inactiveColor = const Color(0x28FFFFFF),
    this.labelFontSize = 10.5,
  });

  @override
  State<PlaybackProgressBar> createState() => _PlaybackProgressBarState();
}

class _PlaybackProgressBarState extends State<PlaybackProgressBar> {
  bool _hovering = false;
  double? _dragRatio;

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final player = context.read<PlayerProvider>();
    final hasSong =
        context.select<PlayerProvider, bool>((p) => p.currentSong != null);
    final accent = context.select<ThemeProvider, Color>((t) => t.primaryColor);
    final isLight = context.select<ThemeProvider, bool>((t) => t.isLight);

    return ValueListenableBuilder<Duration>(
      valueListenable: player.durationNotifier,
      builder: (context, totalDur, _) {
        final totalMs = totalDur.inMilliseconds > 0 ? totalDur.inMilliseconds : 1;

        return ValueListenableBuilder<Duration>(
          valueListenable: player.positionNotifier,
          builder: (context, posDur, _) {
            final ratio = !hasSong
                ? 0.0
                : (_dragRatio ??
                    (posDur.inMilliseconds / totalMs).clamp(0.0, 1.0));
            final displayPos = _dragRatio != null
                ? Duration(milliseconds: (_dragRatio! * totalMs).round())
                : posDur;

            final slider = MouseRegion(
              cursor:
                  hasSong ? SystemMouseCursors.click : SystemMouseCursors.basic,
              onEnter: (_) => setState(() => _hovering = true),
              onExit: (_) => setState(() => _hovering = false),
              child: SizedBox(
                height: widget.showTimeLabels ? 14 : 10,
                child: SliderTheme(
                  data: SliderThemeData(
                    trackHeight: _hovering || _dragRatio != null
                        ? widget.trackHeight + 1.2
                        : widget.trackHeight,
                    thumbShape: RoundSliderThumbShape(
                      enabledThumbRadius:
                          _hovering || _dragRatio != null ? 5.0 : 0.0,
                    ),
                    overlayShape:
                        const RoundSliderOverlayShape(overlayRadius: 9),
                    activeTrackColor: (_hovering || _dragRatio != null)
                        ? (widget.hoverActiveColor ?? accent)
                        : widget.activeColor.withValues(alpha: 0.88),
                    inactiveTrackColor: widget.inactiveColor,
                    thumbColor: AppColors.textPrimary,
                  ),
                  child: Slider(
                    value: ratio,
                    onChanged: !hasSong
                        ? null
                        : (val) => setState(() => _dragRatio = val),
                    onChangeEnd: !hasSong
                        ? null
                        : (val) {
                            setState(() => _dragRatio = null);
                            player.seek(
                              Duration(milliseconds: (val * totalMs).round()),
                            );
                          },
                  ),
                ),
              ),
            );

            if (!widget.showTimeLabels) {
              return slider;
            }

            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                slider,
                const SizedBox(height: 2),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        hasSong ? _formatDuration(displayPos) : '--:--',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: widget.labelFontSize,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      Text(
                        hasSong ? _formatDuration(totalDur) : '--:--',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: widget.labelFontSize,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '$m:${s < 10 ? '0' : ''}$s';
  }
}

/// Apple Music Liquid Glass floating capsule player console ported from glMusic PlayerBar.swift.
class PlayerBar extends StatefulWidget {
  const PlayerBar({super.key});

  @override
  State<PlayerBar> createState() => _PlayerBarState();
}

class _PlayerBarState extends State<PlayerBar> {
  bool _isHoveringCover = false;

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final song = context.select<PlayerProvider, Song?>((p) => p.currentSong);
    final isPlaying = context.select<PlayerProvider, bool>((p) => p.isPlaying);
    final isLoading = context.select<PlayerProvider, bool>((p) => p.isLoading);
    final isShuffled = context.select<PlayerProvider, bool>((p) => p.isShuffled);
    final repeatMode =
        context.select<PlayerProvider, PlayRepeatMode>((p) => p.repeatMode);
    final isShowingLyrics =
        context.select<PlayerProvider, bool>((p) => p.isShowingLyrics);
    final isShowingQueue =
        context.select<PlayerProvider, bool>((p) => p.isShowingQueue);
    final volume = context.select<PlayerProvider, double>((p) => p.volume);
    final errorMsg = context
        .select<PlayerProvider, String?>((p) => p.playbackErrorMessage);
    final isLiked = context.select<PlayerProvider, bool>(
      (p) => song != null && p.likedSongIds.contains(song.id),
    );
    final accent = context.select<ThemeProvider, Color>((t) => t.primaryColor);
    final isLight = context.select<ThemeProvider, bool>((t) => t.isLight);
    final player = context.read<PlayerProvider>();

    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 0, 22, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (errorMsg != null) ...[
            _ErrorBannerToast(
              message: errorMsg,
              onDismiss: player.clearPlaybackError,
            ),
            const SizedBox(height: 8),
          ],
          Container(
            height: 66,
            constraints: const BoxConstraints(maxWidth: 1080),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(33),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.44),
                  blurRadius: 28,
                  offset: const Offset(0, 10),
                ),
                BoxShadow(
                  color: accent.withValues(alpha: 0.08),
                  blurRadius: 24,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(33),
              child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        // Dark grey + a whisper of theme colour, no blue-grey
                        // cast; light alpha so the frosted glass shows through.
                        isLight
                            ? Color.lerp(Colors.white, accent, 0.05)!
                                .withValues(alpha: 0.92)
                            : Color.lerp(const Color(0xFF232323), accent, 0.10)!
                                .withValues(alpha: 0.88),
                        isLight
                            ? Color.lerp(
                                    const Color(0xFFF2F2F5), accent, 0.04)!
                                .withValues(alpha: 0.95)
                            : Color.lerp(const Color(0xFF141414), accent, 0.07)!
                                .withValues(alpha: 0.92),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(33),
                    border: Border.all(
                      color: AppColors.borderLight,
                      width: 0.85,
                    ),
                  ),
                  child: Row(
                    children: [
                      // LEFT: Transport Controls (glMusic style)
                      _buildTransportControls(
                        player: player,
                        accent: accent,
                        isPlaying: isPlaying,
                        isShuffled: isShuffled,
                        repeatMode: repeatMode,
                      ),

                      const SizedBox(width: 18),

                      // CENTER: Cover + Track Meta + Quality + Like + Progress Bar
                      Expanded(
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 520),
                            child: _buildCenterTrackConsole(
                              player: player,
                              accent: accent,
                              song: song,
                              isLoading: isLoading,
                              isLiked: isLiked,
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(width: 18),

                      // RIGHT: Lyrics + Queue + Sleep Timer + Volume
                      _buildRightExtras(
                        player: player,
                        accent: accent,
                        isShowingLyrics: isShowingLyrics,
                        isShowingQueue: isShowingQueue,
                        volume: volume,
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

  Widget _buildTransportControls({
    required PlayerProvider player,
    required Color accent,
    required bool isPlaying,
    required bool isShuffled,
    required PlayRepeatMode repeatMode,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _ControlIconButton(
          icon: CupertinoIcons.shuffle,
          size: 16,
          color: isShuffled ? accent : AppColors.textMuted,
          tooltip: S.shufflePlay,
          onTap: player.toggleShuffle,
        ),
        const SizedBox(width: 4),
        SkipIconButton(
          forward: false,
          size: 24,
          color: AppColors.textPrimary.withValues(alpha: 0.92),
          tooltip: S.previousTrack,
          onTap: player.previous,
        ),
        const SizedBox(width: 6),
        Tooltip(
          message: isPlaying ? S.pauseShortcut : S.playShortcut,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: player.togglePlayPause,
              child: PressableScale(
                child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 36,
                height: 36,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.transparent,
                ),
                alignment: Alignment.center,
                child: PlayPauseIcon(
                  isPlaying: isPlaying,
                  size: 34,
                  color: AppColors.textPrimary,
                ),
              ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        SkipIconButton(
          forward: true,
          size: 24,
          color: AppColors.textPrimary.withValues(alpha: 0.92),
          tooltip: S.nextTrack,
          onTap: player.next,
        ),
        const SizedBox(width: 4),
        _ControlIconButton(
          icon: repeatMode == PlayRepeatMode.one
              ? CupertinoIcons.repeat_1
              : CupertinoIcons.repeat,
          size: 16,
          color: repeatMode != PlayRepeatMode.off ? accent : AppColors.textMuted,
          tooltip: repeatMode.label,
          onTap: player.cycleRepeat,
        ),
      ],
    );
  }

  Widget _buildCenterTrackConsole({
    required PlayerProvider player,
    required Color accent,
    required Song? song,
    required bool isLoading,
    required bool isLiked,
  }) {
    if (song == null) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.surfaceHover,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.music_note_rounded,
                  color: AppColors.textPrimary.withValues(alpha: 0.28),
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                S.nothingPlaying,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const PlaybackProgressBar(
            trackHeight: 2.5,
            showTimeLabels: false,
          ),
        ],
      );
    }

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 38,
          child: Row(
            children: [
              MouseRegion(
                cursor: SystemMouseCursors.click,
                onEnter: (_) => setState(() => _isHoveringCover = true),
                onExit: (_) => setState(() => _isHoveringCover = false),
                child: GestureDetector(
                  onTap: () => player.toggleLyrics(),
                  child: SizedBox(
                    width: 36,
                    height: 36,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CoverImage(
                          url: song.album.picUrl,
                          size: 36,
                          borderRadius: 8,
                        ),
                        AnimatedOpacity(
                          duration: const Duration(milliseconds: 140),
                          opacity: _isHoveringCover ? 1.0 : 0.0,
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              Icons.open_in_full_rounded,
                              color: AppColors.textPrimary,
                              size: 15,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      song.name,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 1),
                    ArtistLinks(
                      artists: song.artists,
                      fallbackText: song.artistText,
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 10.5,
                      ),
                      hoverStyle: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
              ),
              if (isLoading) ...[
                const SizedBox(width: 6),
                SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.8,
                    valueColor: AlwaysStoppedAnimation<Color>(accent),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              const AudioQualityBadge(compact: true),
              const SizedBox(width: 4),
              IconButton(
                icon: Icon(
                  isLiked
                      ? CupertinoIcons.heart_fill
                      : CupertinoIcons.heart,
                  size: 16.5,
                  color: isLiked ? accent : AppColors.textMuted,
                ),
                onPressed: () => player.toggleLike(song),
                tooltip: isLiked ? S.unlike : S.likeThisSong,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        PlaybackProgressBar(
          trackHeight: 2.6,
          showTimeLabels: false,
          hoverActiveColor: accent,
        ),
      ],
    );
  }

  Widget _buildRightExtras({
    required PlayerProvider player,
    required Color accent,
    required bool isShowingLyrics,
    required bool isShowingQueue,
    required double volume,
  }) {
    final isMuted = volume == 0;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _ControlIconButton(
          icon: CupertinoIcons.list_bullet,
          size: 19,
          color: isShowingQueue ? accent : AppColors.textMuted,
          tooltip: S.queueAndHistory,
          onTap: () => player.toggleQueue(),
        ),
        const _SleepTimerMenuButton(),
        const SizedBox(width: 2),
        _ControlIconButton(
          icon: isMuted
              ? CupertinoIcons.speaker_slash_fill
              : volume < 0.5
                  ? CupertinoIcons.speaker_1_fill
                  : CupertinoIcons.speaker_2_fill,
          size: 17.5,
          color: isMuted ? AppColors.textSubtle : AppColors.textSecondary,
          tooltip: isMuted ? S.unmute : S.mute,
          onTap: player.toggleMute,
        ),
        SizedBox(
          width: 70,
          child: SliderTheme(
            data: SliderThemeData(
              trackHeight: 2.6,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 4.0),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 8),
              activeTrackColor: AppColors.textPrimary.withValues(alpha: 0.80),
              inactiveTrackColor: AppColors.textPrimary.withValues(alpha: 0.16),
              thumbColor: AppColors.textPrimary,
            ),
            child: Slider(
              value: volume,
              onChanged: player.setVolume,
            ),
          ),
        ),
      ],
    );
  }
}

class _SleepTimerMenuButton extends StatelessWidget {
  const _SleepTimerMenuButton();

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final timer = context.watch<SleepTimerProvider>();
    final accent = context.select<ThemeProvider, Color>((t) => t.primaryColor);
    final isLight = context.select<ThemeProvider, bool>((t) => t.isLight);
    final player = context.read<PlayerProvider>();

    return PopupMenuButton<String>(
      tooltip: timer.isActive
          ? S.sleepTimerRunning(timer.remainingFormatted)
          : S.sleepTimer,
      offset: const Offset(0, -245),
      color: AppColors.surfaceElevated,
      elevation: 16,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.borderLight, width: 0.8),
      ),
      onSelected: (val) {
        if (val == 'cancel') {
          timer.cancel();
        } else if (val == 'end') {
          timer.startEndOfSong(player);
        } else {
          final mins = int.tryParse(val);
          if (mins != null) timer.startMinutes(mins, player);
        }
      },
      itemBuilder: (ctx) => [
        if (timer.isActive) ...[
          PopupMenuItem(
            value: 'cancel',
            height: 36,
            child: Row(
              children: [
                Icon(Icons.cancel_outlined, size: 15, color: accent),
                const SizedBox(width: 8),
                Text(
                  S.cancelTimer(timer.remainingFormatted),
                  style: TextStyle(color: accent, fontSize: 12.5),
                ),
              ],
            ),
          ),
          const PopupMenuDivider(height: 1),
        ],
        for (final m in SleepTimerProvider.minutePresets)
          PopupMenuItem(
            value: '$m',
            height: 36,
            child: Row(
              children: [
                Text(
                  S.stopAfterMinutes(m),
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 12.5,
                  ),
                ),
                const Spacer(),
                if (timer.kind == SleepTimerKind.minutes &&
                    timer.presetMinutes == m)
                  Icon(Icons.check_rounded, size: 15, color: accent),
              ],
            ),
          ),
        const PopupMenuDivider(height: 1),
        PopupMenuItem(
          value: 'end',
          height: 36,
          child: Row(
            children: [
              Text(
                S.stopAfterCurrentSong,
                style: TextStyle(color: AppColors.textPrimary, fontSize: 12.5),
              ),
              const Spacer(),
              if (timer.kind == SleepTimerKind.endOfSong)
                Icon(Icons.check_rounded, size: 15, color: accent),
            ],
          ),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              timer.isActive
                  ? CupertinoIcons.moon_fill
                  : CupertinoIcons.moon,
              size: 17,
              color: timer.isActive ? accent : AppColors.textMuted,
            ),
            if (timer.isActive) ...[
              const SizedBox(width: 3),
              Text(
                timer.shortBadgeText,
                style: TextStyle(
                  color: accent,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ErrorBannerToast extends StatelessWidget {
  final String message;
  final VoidCallback onDismiss;

  const _ErrorBannerToast({
    required this.message,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    return GlassSurface(
      borderRadius: 99,
      blurSigma: 20,
      tintColor: const Color(0xFF2B1D12).withValues(alpha: 0.88),
      borderColor: const Color(0xFFFFB340).withValues(alpha: 0.45),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.info_outline_rounded,
            color: Color(0xFFFFB340),
            size: 14,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              message,
              style: const TextStyle(
                color: Color(0xFFFFD89B),
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: onDismiss,
            child: const MouseRegion(
              cursor: SystemMouseCursors.click,
              child: Icon(
                Icons.close_rounded,
                size: 13,
                color: Color(0xFFFFD89B),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ControlIconButton extends StatefulWidget {
  final IconData icon;
  final double size;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;
  final double pressDx;

  const _ControlIconButton({
    required this.icon,
    required this.size,
    required this.color,
    required this.tooltip,
    required this.onTap,
    this.pressDx = 0,
  });

  @override
  State<_ControlIconButton> createState() => _ControlIconButtonState();
}

class _ControlIconButtonState extends State<_ControlIconButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: PressableScale(
            pressDx: widget.pressDx,
            child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: Colors.transparent,
            ),
            child: Icon(
              widget.icon,
              size: widget.size,
              color: _hover ? AppColors.textPrimary : widget.color,
            ),
            ),
          ),
        ),
      ),
    );
  }
}
