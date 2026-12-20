import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../components/audio_quality_badge.dart';
import '../components/shared_ui.dart';
import '../models/app_theme.dart';
import '../models/music.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';
import '../l10n/app_strings.dart';
import '../providers/language_provider.dart';

/// 私人 FM:进入页面自动开启(与原版 Swift onAppear 一致),队列由
/// PlayerProvider 从 /api/personal_fm 续拉,永不绕回队首。
/// 垃圾桶 = 不喜欢并跳过,红心 = 喜欢(本地收藏 + 云端 like)。
class PersonalFmView extends StatefulWidget {
  const PersonalFmView({super.key});

  @override
  State<PersonalFmView> createState() => _PersonalFmViewState();
}

class _PersonalFmViewState extends State<PersonalFmView> {
  bool _showTrashToast = false;
  Timer? _toastTimer;
  double? _seekPreviewSec;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<PlayerProvider>().startPersonalFm();
      }
    });
  }

  @override
  void dispose() {
    _toastTimer?.cancel();
    super.dispose();
  }

  void _handleTrash(PlayerProvider player) {
    setState(() => _showTrashToast = true);
    player.trashCurrentFmSong();
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(milliseconds: 2500), () {
      if (mounted) setState(() => _showTrashToast = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final player = context.watch<PlayerProvider>();
    final theme = context.watch<ThemeProvider>();
    final accent = theme.primaryColor;
    final song = player.currentSong;
    final inFm = player.isPersonalFm && song != null;

    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        Positioned(
          top: -20,
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                accent.withValues(alpha: 0.16),
                theme.currentTheme.ambientDeep.withValues(alpha: 0.35),
                Colors.transparent,
              ],
            ),
          ),
          ),
        ),
        SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(40, 2, 40, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
            Row(
              children: [
                Text(
                  S.personalFm,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(width: 10),
                if (inFm)
                  EqualizerIndicator(
                    isPlaying: player.isPlaying,
                    color: accent,
                    size: 16,
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              S.fmSubtitle,
              style: TextStyle(color: AppColors.textMuted, fontSize: 13),
            ),
            const SizedBox(height: 150),
            if (player.isFmLoading)
              _buildLoading(accent)
            else if (player.fmError != null && !inFm)
              ContentStateView(
                icon: Icons.radio_rounded,
                title: player.fmError!,
                subtitle: player.userProfile == null
                    ? S.fmLoginToStart
                    : S.fmErrorHint,
                actionLabel: S.retry,
                onAction: () => player.startPersonalFm(),
              )
            else if (!inFm)
              _buildStart(player, accent)
            else
              _buildNowPlaying(context, player, theme, song),
            ],
          ),
        ),
        Positioned(
          top: 20,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: _showTrashToast ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: Center(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    S.fmTrashed,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLoading(Color accent) {
    return Padding(
      padding: const EdgeInsets.only(top: 80),
      child: Column(
        children: [
          SizedBox(
            width: 34,
            height: 34,
            child: CircularProgressIndicator(strokeWidth: 3, color: accent),
          ),
          const SizedBox(height: 16),
          Text(
            S.fmPicking,
            style: TextStyle(color: AppColors.textMuted, fontSize: 13.5),
          ),
        ],
      ),
    );
  }

  Widget _buildStart(PlayerProvider player, Color accent) {
    return Padding(
      padding: const EdgeInsets.only(top: 64),
      child: Column(
        children: [
          Icon(Icons.radio_rounded, size: 56, color: accent),
          const SizedBox(height: 18),
          Text(
            S.personalFm,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 24,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            S.fmHeroSubtitle,
            style: TextStyle(color: AppColors.textMuted, fontSize: 14),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () => player.startPersonalFm(),
            icon: const Icon(CupertinoIcons.play_fill, size: 18),
            label: Text(S.fmStartNow),
            style: FilledButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: Colors.white,
              padding:
                  const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNowPlaying(
    BuildContext context,
    PlayerProvider player,
    ThemeProvider theme,
    Song song,
  ) {
    final accent = theme.primaryColor;
    final isLiked = player.likedSongIds.contains(song.id);

    final cover = MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => player.toggleLyrics(true),
        child: _VinylDisc(
          coverUrl: song.album.picUrl,
          isPlaying: player.isPlaying,
        ),
      ),
    );

    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          song.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 27,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Flexible(
              child: ArtistLinks(
                artists: song.artists,
                fallbackText: song.artistText,
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            if (song.album.name.isNotEmpty) ...[
              Text(
                ' · ',
                style: TextStyle(color: AppColors.textSubtle, fontSize: 13),
              ),
              Flexible(
                child: Text(
                  song.album.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textSubtle,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        const Align(
          alignment: Alignment.centerLeft,
          child: AudioQualityBadge(),
        ),
        const SizedBox(height: 10),
        ValueListenableBuilder<int>(
          valueListenable: player.currentLyricIndexNotifier,
          builder: (context, idx, _) {
            final line = (idx >= 0 && idx < player.lyrics.length)
                ? player.lyrics[idx].text
                : '';
            if (line.isEmpty) return const SizedBox(height: 22);
            return MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => player.toggleLyrics(true),
                child: Row(
              children: [
                Icon(Icons.format_quote_rounded, size: 16, color: accent),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    line,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: accent,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 18),
        Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: 0.8,
            child: Column(
              children: [
                _buildProgress(player, accent),
                const SizedBox(height: 10),
                Row(
          children: [
            _circleButton(
              icon: CupertinoIcons.trash,
              tooltip: S.fmDislikeTooltip,
              color: AppColors.textSecondary,
              onPressed: () => _handleTrash(player),
            ),
            const Spacer(),
            _circleButton(
              icon: CupertinoIcons.backward_fill,
              tooltip: S.fmPreviousTooltip,
              color: AppColors.textPrimary,
              size: 42,
              iconSize: 22,
              onPressed: () => player.previous(),
            ),
            const SizedBox(width: 14),
            _playPauseButton(player, accent),
            const SizedBox(width: 14),
            _circleButton(
              icon: CupertinoIcons.forward_fill,
              tooltip: S.nextSong,
              color: AppColors.textPrimary,
              size: 42,
              iconSize: 22,
              onPressed: () => player.next(),
            ),
            const Spacer(),
            _circleButton(
              icon: isLiked
                  ? CupertinoIcons.heart_fill
                  : CupertinoIcons.heart,
              tooltip: isLiked ? S.unlike : S.likeThisSong,
              color: isLiked ? accent : AppColors.textSecondary,
              onPressed: () => player.toggleLike(song),
            ),
                ],
                ),
              ],
            ),
          ),
        ),
        if (player.fmError != null) ...[
          const SizedBox(height: 8),
          Text(
            player.fmError!,
            style: const TextStyle(color: Colors.orangeAccent, fontSize: 12.5),
          ),
        ],
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 680) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              cover,
              const SizedBox(height: 28),
              SizedBox(width: 380, child: info),
            ],
          );
        }
        return Align(
          alignment: Alignment.center,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                cover,
                const SizedBox(width: 36),
                Expanded(child: info),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildProgress(PlayerProvider player, Color accent) {
    return ValueListenableBuilder<Duration>(
      valueListenable: player.positionNotifier,
      builder: (context, position, _) {
        return ValueListenableBuilder<Duration>(
          valueListenable: player.durationNotifier,
          builder: (context, duration, _) {
            final totalSec = duration.inSeconds.toDouble();
            final posSec = (_seekPreviewSec ?? position.inSeconds.toDouble())
                .clamp(0.0, totalSec > 0 ? totalSec : 0.0);
            return Column(
              children: [
                Row(
                  children: [
                    Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      thumbShape:
                          const RoundSliderThumbShape(enabledThumbRadius: 3.5),
                      overlayShape:
                          const RoundSliderOverlayShape(overlayRadius: 10),
                      activeTrackColor: accent,
                      inactiveTrackColor:
                          AppColors.textPrimary.withValues(alpha: 0.16),
                      thumbColor: accent,
                    ),
                    child: Slider(
                      value: totalSec > 0 ? posSec : 0,
                      max: totalSec > 0 ? totalSec : 1,
                      onChanged: totalSec > 0
                          ? (v) => setState(() => _seekPreviewSec = v)
                          : null,
                      onChangeEnd: totalSec > 0
                          ? (v) {
                              player.seek(Duration(seconds: v.round()));
                              setState(() => _seekPreviewSec = null);
                            }
                          : null,
                    ),
                  ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text(
                      _formatSec(posSec.round()),
                      style: TextStyle(
                          color: AppColors.textMuted, fontSize: 11),
                    ),
                    const Spacer(),
                    Text(
                      '-${_formatSec((totalSec - posSec).round().clamp(0, 99999))}',
                      style: TextStyle(
                          color: AppColors.textMuted, fontSize: 11),
                    ),
                  ],
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _playPauseButton(PlayerProvider player, Color accent) {
    return Tooltip(
      message: player.isPlaying ? S.pause : S.play,
      child: PressableScale(
        child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: accent.withValues(alpha: 0.45),
              blurRadius: 18,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Material(
        color: accent,
        shape: const CircleBorder(),
        child: InkWell(
          hoverColor: Colors.transparent,
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          customBorder: const CircleBorder(),
          onTap: () => player.togglePlayPause(),
          child: SizedBox(
            width: 56,
            height: 56,
            child: player.isLoading
                ? const Padding(
                    padding: EdgeInsets.all(15),
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                : PlayPauseIcon(
                    isPlaying: player.isPlaying,
                    size: 31,
                    color: Colors.white,
                  ),
          ),
        ),
        ),
        ),
      ),
    );
  }

  Widget _circleButton({
    required IconData icon,
    required String tooltip,
    required Color color,
    required VoidCallback onPressed,
    double size = 38,
    double iconSize = 18,
  }) {
    return Tooltip(
      message: tooltip,
      child: PressableScale(
        pressDx: icon == CupertinoIcons.backward_fill
            ? -5
            : icon == CupertinoIcons.forward_fill
                ? 5
                : 0,
        child: Material(
        color: Colors.transparent,
        shape: CircleBorder(
          side: BorderSide(
            color: AppColors.textPrimary.withValues(alpha: 0.18),
            width: 1,
          ),
        ),
        child: InkWell(
          hoverColor: Colors.transparent,
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: size,
            height: size,
            child: icon == CupertinoIcons.backward_fill ||
                    icon == CupertinoIcons.forward_fill
                ? Center(
                    child: SkipIconButton(
                      forward: icon == CupertinoIcons.forward_fill,
                      size: iconSize,
                      color: color,
                      tooltip: tooltip,
                      onTap: onPressed,
                    ),
                  )
                : Icon(icon, color: color, size: iconSize),
          ),
        ),
        ),
      ),
    );
  }

  String _formatSec(int sec) {
    final m = sec ~/ 60;
    final s = sec % 60;
    return '$m:${s < 10 ? '0' : ''}$s';
  }
}

/// 黑胶唱片:黑色同心圆盘 + 中央圆形封面,播放时缓慢旋转。
class _VinylDisc extends StatefulWidget {
  final String coverUrl;
  final bool isPlaying;
  const _VinylDisc({required this.coverUrl, required this.isPlaying});

  @override
  State<_VinylDisc> createState() => _VinylDiscState();
}

class _VinylDiscState extends State<_VinylDisc>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 24),
  );

  @override
  void initState() {
    super.initState();
    if (widget.isPlaying) _controller.repeat();
  }

  @override
  void didUpdateWidget(_VinylDisc old) {
    super.didUpdateWidget(old);
    if (widget.isPlaying && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.isPlaying && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
      width: 264,
      height: 264,
      child: Container(
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.black45,
              blurRadius: 28,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: RotationTransition(
        turns: _controller,
        child: Container(
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Color(0xFF0A0A0A),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              for (final d in [233.0, 204.0, 174.0])
                Container(
                  width: d,
                  height: d,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.05),
                      width: 8,
                    ),
                  ),
                ),
              ClipOval(
                child: CoverImage(
                  url: widget.coverUrl,
                  size: 137,
                  borderRadius: 69,
                  placeholderIcon: Icons.radio_rounded,
                ),
              ),
              Container(
                width: 18,
                height: 18,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFF0A0A0A),
                ),
              ),
            ],
          ),
        ),
        ),
      ),
      ),
    );
  }
}
