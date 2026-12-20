import 'dart:async';
import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/app_theme.dart';
import '../models/music.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';
import '../l10n/app_strings.dart';
import '../providers/language_provider.dart';

/// High-performance downsampled cover image with crisp hairline specular rim.
class CoverImage extends StatelessWidget {
  final String url;
  final double size;
  final double? height;
  final double borderRadius;
  final IconData placeholderIcon;
  final BoxFit fit;
  final bool showBorder;

  const CoverImage({
    super.key,
    required this.url,
    required this.size,
    this.height,
    this.borderRadius = 8,
    this.placeholderIcon = Icons.music_note_rounded,
    this.fit = BoxFit.cover,
    this.showBorder = true,
  });

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final h = height ?? size;
    final cacheW = (size * 1.5).round().clamp(48, 1024);

    return Container(
      width: size,
      height: h,
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (url.isNotEmpty)
              CachedNetworkImage(
                imageUrl: url,
                fit: fit,
                memCacheWidth: cacheW,
                fadeInDuration: Duration.zero,
                fadeOutDuration: Duration.zero,
                placeholder: (_, _) => _placeholder(h),
                errorWidget: (_, _, _) => _placeholder(h),
              )
            else
              _placeholder(h),
            if (showBorder)
              IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(borderRadius),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.10),
                      width: 0.7,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _placeholder(double h) {
    return Container(
      color: AppColors.surfaceElevated,
      alignment: Alignment.center,
      child: Icon(
        placeholderIcon,
        size: (h * 0.42).clamp(14.0, 56.0),
        color: AppColors.textSubtle,
      ),
    );
  }
}

/// Three-bar animated equalizer that pauses completely when [isPlaying] is false.
class EqualizerIndicator extends StatefulWidget {
  final bool isPlaying;
  final Color color;
  final double size;

  const EqualizerIndicator({
    super.key,
    required this.isPlaying,
    required this.color,
    this.size = 14,
  });

  @override
  State<EqualizerIndicator> createState() => _EqualizerIndicatorState();
}

class _EqualizerIndicatorState extends State<EqualizerIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    );
    if (widget.isPlaying) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant EqualizerIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying != oldWidget.isPlaying) {
      if (widget.isPlaying) {
        _controller.repeat(reverse: true);
      } else {
        _controller.stop();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    return RepaintBoundary(
      child: SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;
          final h1 = widget.isPlaying ? (0.35 + 0.65 * t) : 0.35;
          final h2 = widget.isPlaying ? (0.95 - 0.55 * t) : 0.62;
          final h3 = widget.isPlaying ? (0.45 + 0.55 * (1 - t)) : 0.45;
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _bar(h1),
              _bar(h2),
              _bar(h3),
            ],
          );
        },
      ),
      ),
    );
  }

  Widget _bar(double heightRatio) {
    final w = (widget.size * 0.20).clamp(2.0, 3.5);
    return Container(
      width: w,
      height: widget.size * heightRatio,
      decoration: BoxDecoration(
        color: widget.color,
        borderRadius: BorderRadius.circular(w / 2),
      ),
    );
  }
}

/// Renders clickable per-artist links separated by " / ".
class ArtistLinks extends StatelessWidget {
  final List<Artist> artists;
  final String fallbackText;
  final TextStyle style;
  final TextStyle? hoverStyle;
  final Color? separatorColor;
  final VoidCallback? onBeforeNavigate;

  const ArtistLinks({
    super.key,
    required this.artists,
    required this.fallbackText,
    required this.style,
    this.hoverStyle,
    this.separatorColor,
    this.onBeforeNavigate,
  });

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    if (artists.isEmpty) {
      return Text(
        fallbackText,
        style: style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < artists.length; i++) ...[
            if (i > 0)
              Text(
                ' / ',
                style: style.copyWith(
                  color: separatorColor ??
                      style.color?.withValues(alpha: 0.55),
                ),
              ),
            _SingleArtistLink(
              artist: artists[i],
              style: style,
              hoverStyle: hoverStyle,
              onBeforeNavigate: onBeforeNavigate,
            ),
          ],
        ],
      ),
    );
  }
}

class _SingleArtistLink extends StatefulWidget {
  final Artist artist;
  final TextStyle style;
  final TextStyle? hoverStyle;
  final VoidCallback? onBeforeNavigate;

  const _SingleArtistLink({
    required this.artist,
    required this.style,
    this.hoverStyle,
    this.onBeforeNavigate,
  });

  @override
  State<_SingleArtistLink> createState() => _SingleArtistLinkState();
}

class _SingleArtistLinkState extends State<_SingleArtistLink> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final canTap = widget.artist.id > 0;
    final effectiveStyle = _hover && canTap
        ? (widget.hoverStyle ??
            widget.style.copyWith(
              color: AppColors.textPrimary,
              decoration: TextDecoration.underline,
              decorationColor: AppColors.textMuted,
            ))
        : widget.style;

    return MouseRegion(
      cursor: canTap ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) {
        if (canTap && !_hover) setState(() => _hover = true);
      },
      onExit: (_) {
        if (_hover) setState(() => _hover = false);
      },
      child: GestureDetector(
        onTap: canTap
            ? () {
                widget.onBeforeNavigate?.call();
                context.read<PlayerProvider>().navigateTo(
                      'artistDetail',
                      id: widget.artist.id,
                      title: widget.artist.name,
                      meta: widget.artist,
                    );
              }
            : null,
        child: Text(widget.artist.name, style: effectiveStyle),
      ),
    );
  }
}

/// Reusable frosted Liquid Glass container.
class GlassSurface extends StatelessWidget {
  final Widget child;
  final double borderRadius;
  final double blurSigma;
  final Color? tintColor;
  final Color? borderColor;
  final EdgeInsetsGeometry? padding;
  final List<BoxShadow>? shadows;

  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = 20,
    this.blurSigma = 30,
    this.tintColor,
    this.borderColor,
    this.padding,
    this.shadows,
  });

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: shadows ??
            [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.48),
                blurRadius: 32,
                offset: const Offset(0, 12),
              ),
            ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: tintColor ?? AppColors.surfaceElevated.withValues(alpha: 0.88),
              borderRadius: BorderRadius.circular(borderRadius),
              border: Border.all(
                color: borderColor ?? AppColors.borderLight,
                width: 0.8,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Unified polished empty / error state view with optional retry button.
class ContentStateView extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  const ContentStateView({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final primary = context.select<ThemeProvider, Color>((t) => t.primaryColor);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 64, horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: AppColors.surfaceHover,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.borderSubtle, width: 0.8),
              ),
              child: Icon(icon, size: 26, color: AppColors.textMuted),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12.5,
                ),
                textAlign: TextAlign.center,
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 18),
              PrimaryPillButton(
                icon: Icons.refresh_rounded,
                label: actionLabel!,
                color: primary,
                onPressed: onAction,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class PrimaryPillButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onPressed;

  const PrimaryPillButton({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    return ElevatedButton.icon(
      icon: Icon(icon, size: 19),
      label: Text(
        label,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
      ),
      style: ElevatedButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        elevation: 0,
      ),
      onPressed: onPressed,
    );
  }
}

class SecondaryPillButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  const SecondaryPillButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    return OutlinedButton.icon(
      icon: Icon(icon, size: 17),
      label: Text(
        label,
        style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
      ),
      style: OutlinedButton.styleFrom(
        backgroundColor: AppColors.textPrimary.withValues(alpha: 0.08),
        foregroundColor: AppColors.textPrimary,
        side: BorderSide.none,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      ),
      onPressed: onPressed,
    );
  }
}

class SongListHeader extends StatelessWidget {
  final bool showCover;
  final bool showAlbum;

  SongListHeader({
    super.key,
    this.showCover = true,
    this.showAlbum = true,
  });

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              SizedBox(
                width: 34,
                child: Text(
                  '#',
                  style: TextStyle(color: AppColors.textSubtle, fontSize: 11.5),
                ),
              ),
              SizedBox(width: showCover ? 58 : 4),
              Expanded(
                flex: 5,
                child: Text(
                  S.columnSong,
                  style: TextStyle(color: AppColors.textSubtle, fontSize: 11.5),
                ),
              ),
              Expanded(
                flex: 3,
                child: Text(
                  S.columnArtist,
                  style: TextStyle(color: AppColors.textSubtle, fontSize: 11.5),
                ),
              ),
              if (showAlbum)
                Expanded(
                  flex: 4,
                  child: Text(
                    S.columnAlbum,
                    style: TextStyle(color: AppColors.textSubtle, fontSize: 11.5),
                  ),
                ),
              SizedBox(
                width: 72,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Icon(
                    Icons.schedule_rounded,
                    size: 15,
                    color: AppColors.textSubtle,
                  ),
                ),
              ),
            ],
          ),
        ),
        Divider(color: AppColors.borderSubtle, height: 1),
        const SizedBox(height: 6),
      ],
    );
  }
}

/// Subtle pulse skeleton block for initial loading states.
class ShimmerBox extends StatefulWidget {
  final double? width;
  final double? height;
  final double borderRadius;

  const ShimmerBox({
    super.key,
    this.width,
    this.height,
    this.borderRadius = 10,
  });

  @override
  State<ShimmerBox> createState() => _ShimmerBoxState();
}

class _ShimmerBoxState extends State<ShimmerBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final alpha = 0.035 + 0.045 * _ctrl.value;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: AppColors.textPrimary.withValues(alpha: alpha),
            borderRadius: BorderRadius.circular(widget.borderRadius),
          ),
        );
      },
    );
  }
}

class PlaylistGridSkeleton extends StatelessWidget {
  final int itemCount;
  const PlaylistGridSkeleton({super.key, this.itemCount = 10});

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = (constraints.maxWidth / 172).floor().clamp(4, 6);
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: 20,
            mainAxisSpacing: 24,
            childAspectRatio: 0.76,
          ),
          itemCount: itemCount,
          itemBuilder: (_, _) => const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: ShimmerBox(borderRadius: 13)),
              SizedBox(height: 10),
              ShimmerBox(width: 120, height: 13, borderRadius: 5),
              SizedBox(height: 5),
              ShimmerBox(width: 80, height: 11, borderRadius: 5),
            ],
          ),
        );
      },
    );
  }
}

class SongListSkeleton extends StatelessWidget {
  final int itemCount;
  const SongListSkeleton({super.key, this.itemCount = 8});

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    return Column(
      children: List.generate(
        itemCount,
        (_) => const Padding(
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              ShimmerBox(width: 22, height: 14, borderRadius: 4),
              SizedBox(width: 16),
              ShimmerBox(width: 40, height: 40, borderRadius: 7),
              SizedBox(width: 14),
              Expanded(
                flex: 5,
                child: ShimmerBox(height: 14, borderRadius: 5),
              ),
              SizedBox(width: 24),
              Expanded(
                flex: 3,
                child: ShimmerBox(height: 12, borderRadius: 5),
              ),
              SizedBox(width: 32),
              ShimmerBox(width: 42, height: 12, borderRadius: 5),
            ],
          ),
        ),
      ),
    );
  }
}

String formatPlayCount(int count) => S.playCount(count);

/// Compact inline filter bar for virtualized song lists.
class QuickFilterBar extends StatelessWidget {
  final TextEditingController controller;
  final String? hintText;
  final ValueChanged<String> onChanged;

  QuickFilterBar({
    super.key,
    required this.controller,
    this.hintText,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final accent = context.select<ThemeProvider, Color>((t) => t.primaryColor);
    return Container(
      width: 260,
      height: 34,
      decoration: BoxDecoration(
        color: AppColors.surfaceHover,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: AppColors.borderSubtle, width: 0.8),
      ),
      child: Row(
        children: [
          const SizedBox(width: 11),
          Icon(Icons.filter_list_rounded, size: 15, color: AppColors.textMuted),
          const SizedBox(width: 7),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              cursorColor: accent,
              style: TextStyle(color: AppColors.textPrimary, fontSize: 12.5),
              decoration: InputDecoration(
                hintText: hintText ?? S.filterHint,
                hintStyle: TextStyle(color: AppColors.textSubtle, fontSize: 12),
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 7),
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            GestureDetector(
              onTap: () {
                controller.clear();
                onChanged('');
              },
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(Icons.close_rounded, size: 14, color: AppColors.textMuted),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Overlay-based confirmation dialog. Deliberately NOT showDialog:
/// popping a material dialog/menu route crashes the macOS
/// accessibility bridge (AXTree update, process exit) when semantics
/// are enabled. An OverlayEntry avoids the route entirely.
Future<bool> showGlassConfirm(
  BuildContext context, {
  required String title,
  required String content,
  required String confirmLabel,
  required Color accent,
}) async {
  final overlay = Overlay.of(context);
  late OverlayEntry entry;
  final completer = Completer<bool>();
  void finish(bool value) {
    if (completer.isCompleted) return;
    if (entry.mounted) entry.remove();
    completer.complete(value);
  }

  entry = OverlayEntry(
      builder: (ctx) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => finish(false),
              child: Container(
                color: Colors.black.withValues(alpha: 0.62),
              ),
            ),
          ),
          Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOutCubic,
              builder: (ctx, t, child) => Opacity(
                opacity: t,
                child: Transform.scale(scale: 0.96 + 0.04 * t, child: child),
              ),
              child: GlassSurface(
                borderRadius: 20,
                blurSigma: 28,
                tintColor:
                    AppColors.surfaceElevated.withValues(alpha: 0.94),
                padding: const EdgeInsets.all(22),
                child: SizedBox(
                  width: 320,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        content,
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 13,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: () => finish(false),
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.textMuted,
                            ),
                            child: Text(S.cancel),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton(
                            onPressed: () => finish(true),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: accent,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18),
                              ),
                            ),
                            child: Text(confirmLabel),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  overlay.insert(entry);
  return completer.future;
}

/// Detail-page fixed header, native style: no card container, large
/// cover on the left, eyebrow / title / description / meta on the
/// right, Play / Shuffle / Download All pills aligned with the
/// cover's bottom edge.
class DetailHeader extends StatelessWidget {
  final String coverUrl;
  final IconData placeholderIcon;
  final bool circularCover;
  final String eyebrow;
  final String title;
  final String? description;
  final Widget? meta;
  final Color accent;
  final VoidCallback? onPlay;
  final String? playLabel;
  final VoidCallback? onShuffle;
  final VoidCallback? onDownloadAll;
  final List<Widget> extraActions;
  final Widget? trailing;

  const DetailHeader({
    super.key,
    required this.coverUrl,
    this.placeholderIcon = Icons.queue_music_rounded,
    this.circularCover = false,
    required this.eyebrow,
    required this.title,
    this.description,
    this.meta,
    required this.accent,
    this.onPlay,
    this.playLabel,
    this.onShuffle,
    this.onDownloadAll,
    this.extraActions = const [],
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    const coverSize = 168.0;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            decoration: BoxDecoration(
              shape: circularCover ? BoxShape.circle : BoxShape.rectangle,
              borderRadius:
                  circularCover ? null : BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.45),
                  blurRadius: 28,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: circularCover
                ? ClipOval(
                    child: CoverImage(
                      url: coverUrl,
                      size: coverSize,
                      borderRadius: coverSize / 2,
                      placeholderIcon: placeholderIcon,
                    ),
                  )
                : CoverImage(
                    url: coverUrl,
                    size: coverSize,
                    borderRadius: 14,
                    placeholderIcon: placeholderIcon,
                  ),
          ),
          const SizedBox(width: 26),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  eyebrow,
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  title,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                    height: 1.2,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (description != null && description!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    description!,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                      height: 1.45,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                if (meta != null) ...[
                  const SizedBox(height: 6),
                  meta!,
                ],
                const Spacer(),
                Row(
                  children: [
                    PrimaryPillButton(
                      icon: Icons.play_arrow_rounded,
                      label: playLabel ?? S.play,
                      color: accent,
                      onPressed: onPlay,
                    ),
                    if (onShuffle != null) ...[
                      const SizedBox(width: 12),
                      SecondaryPillButton(
                        icon: Icons.shuffle_rounded,
                        label: S.shufflePlay,
                        onPressed: onShuffle,
                      ),
                    ],
                    if (onDownloadAll != null) ...[
                      const SizedBox(width: 12),
                      SecondaryPillButton(
                        icon: Icons.download_rounded,
                        label: S.downloadAll,
                        onPressed: onDownloadAll,
                      ),
                    ],
                    for (final action in extraActions) ...[
                      const SizedBox(width: 12),
                      action,
                    ],
                    const Spacer(),
                    if (trailing != null) trailing!,
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Download-all with snackbar feedback, shared by detail pages.
Future<void> downloadAllWithFeedback(
  BuildContext context,
  List<Song> songs,
  Future<int> Function() run,
) async {
  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(
    SnackBar(content: Text(S.downloadAllStarted(songs.length))),
  );
  final ok = await run();
  messenger.showSnackBar(
    SnackBar(content: Text(S.downloadAllDone(ok, songs.length))),
  );
}

/// Press feedback: scales the child down while pressed and springs back
/// on release. Uses a Listener so it never steals the child's tap.
class PressableScale extends StatefulWidget {
  final Widget child;
  final double pressDx;
  const PressableScale({super.key, required this.child, this.pressDx = 0});

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressed = false;

  void _set(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedSlide(
            offset: Offset(_pressed ? widget.pressDx / 30 : 0, 0),
            duration: Duration(milliseconds: _pressed ? 90 : 320),
            curve: _pressed ? Curves.easeOut : Curves.easeOutBack,
            child: AnimatedScale(
              scale: _pressed ? 0.88 : 1.0,
              duration: Duration(milliseconds: _pressed ? 90 : 300),
              curve: _pressed ? Curves.easeOut : Curves.easeOutBack,
              child: widget.child,
            ),
          ),
        ],
      ),
    );
  }
}

/// Previous/next button, Apple Music style: on tap the icon slides out
/// in the skip direction while a fresh copy slides in behind it.
class SkipIconButton extends StatefulWidget {
  final bool forward;
  final double size;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;
  const SkipIconButton({
    super.key,
    required this.forward,
    required this.size,
    required this.color,
    required this.tooltip,
    required this.onTap,
  });

  @override
  State<SkipIconButton> createState() => _SkipIconButtonState();
}

class _SkipIconButtonState extends State<SkipIconButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
  );
  bool _pressed = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _icon() => Icon(
        widget.forward
            ? CupertinoIcons.forward_fill
            : CupertinoIcons.backward_fill,
        size: widget.size,
        color: widget.color,
      );

  @override
  Widget build(BuildContext context) {
    final dir = widget.forward ? 1.0 : -1.0;
    final travel = widget.size * 0.55;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Listener(
          onPointerDown: (_) => setState(() => _pressed = true),
          onPointerUp: (_) => setState(() => _pressed = false),
          onPointerCancel: (_) => setState(() => _pressed = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              _controller.forward(from: 0);
              widget.onTap();
            },
            child: SizedBox(
              width: widget.size * 1.35,
              height: widget.size * 1.35,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  AnimatedScale(
                    scale: _pressed ? 0.86 : 1.0,
                    duration: Duration(milliseconds: _pressed ? 90 : 260),
                    curve: _pressed ? Curves.easeOut : Curves.easeOutBack,
                    child: AnimatedBuilder(
                    animation: _controller,
                    builder: (context, _) {
                      final t = Curves.easeOutCubic.transform(_controller.value);
                      return Stack(
                        alignment: Alignment.center,
                        clipBehavior: Clip.none,
                        children: [
                          if (_controller.isAnimating)
                            Transform.translate(
                              offset: Offset(dir * travel * t, 0),
                              child: Opacity(
                                opacity: (1 - t).clamp(0.0, 1.0),
                                child: _icon(),
                              ),
                            ),
                          Transform.translate(
                            offset: Offset(
                              _controller.isAnimating
                                  ? -dir * travel * (1 - t)
                                  : 0,
                              0,
                            ),
                            child: Opacity(
                              opacity: _controller.isAnimating
                                  ? t.clamp(0.0, 1.0)
                                  : 1.0,
                              child: _icon(),
                            ),
                          ),
                        ],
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
    );
  }
}

/// Play/pause icon with the native sequential morph: the old icon
/// shrinks away first, then the new one grows in with a slight overshoot.
class PlayPauseIcon extends StatelessWidget {
  final bool isPlaying;
  final double size;
  final Color color;
  const PlayPauseIcon({
    super.key,
    required this.isPlaying,
    required this.size,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 360),
      switchInCurve: const Interval(0.45, 1.0, curve: Curves.easeOutBack),
      switchOutCurve: const Interval(0.0, 0.45, curve: Curves.easeIn),
      transitionBuilder: (child, animation) => ScaleTransition(
        scale: Tween<double>(begin: 0.15, end: 1.0).animate(animation),
        child: FadeTransition(opacity: animation, child: child),
      ),
      child: Icon(
        isPlaying ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill,
        key: ValueKey<bool>(isPlaying),
        size: size,
        color: color,
      ),
    );
  }
}
