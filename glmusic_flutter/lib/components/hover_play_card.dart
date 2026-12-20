import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/app_theme.dart';
import '../providers/theme_provider.dart';
import 'shared_ui.dart';
import '../providers/language_provider.dart';

class HoverPlayCard extends StatefulWidget {
  final String title;
  final String? subtitle;
  final String imageUrl;
  final int? playCount;
  final bool playCountBelow;
  final VoidCallback onTap;
  final VoidCallback onPlay;

  const HoverPlayCard({
    super.key,
    required this.title,
    this.subtitle,
    required this.imageUrl,
    this.playCount,
    this.playCountBelow = false,
    required this.onTap,
    required this.onPlay,
  });

  @override
  State<HoverPlayCard> createState() => _HoverPlayCardState();
}

class _HoverPlayCardState extends State<HoverPlayCard> {
  bool _isHovering = false;

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final primaryColor =
        context.select<ThemeProvider, Color>((t) => t.primaryColor);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovering = true),
      onExit: (_) => setState(() => _isHovering = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                transform:
                    Matrix4.translationValues(0, _isHovering ? -4.0 : 0.0, 0),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(13),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black
                          .withValues(alpha: _isHovering ? 0.30 : 0.0),
                      blurRadius: _isHovering ? 10 : 0,
                      offset: Offset(0, _isHovering ? 10 : 5),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(13),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      AnimatedScale(
                        scale: _isHovering ? 1.045 : 1.0,
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeOutCubic,
                        child: CoverImage(
                          url: widget.imageUrl,
                          size: 240,
                          borderRadius: 13,
                          showBorder: false,
                        ),
                      ),

                      AnimatedOpacity(
                        duration: const Duration(milliseconds: 200),
                        opacity: _isHovering ? 1.0 : 0.0,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.45),
                              ],
                              stops: const [0.45, 1.0],
                            ),
                          ),
                        ),
                      ),

                      IgnorePointer(
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(
                              color: Colors.white
                                  .withValues(alpha: _isHovering ? 0.16 : 0.07),
                              width: 0.8,
                            ),
                          ),
                        ),
                      ),

                      if (widget.playCount != null && !widget.playCountBelow)
                        Positioned(
                          top: 8,
                          right: 8,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: BackdropFilter(
                              filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.44),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.12),
                                    width: 0.5,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      CupertinoIcons.play_fill,
                                      color: Colors.white70,
                                      size: 11,
                                    ),
                                    const SizedBox(width: 2),
                                    Text(
                                      formatPlayCount(widget.playCount!),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w500,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),

                      AnimatedPositioned(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        right: 10,
                        bottom: _isHovering ? 10 : -44,
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 200),
                          opacity: _isHovering ? 1.0 : 0.0,
                          child: GestureDetector(
                            onTap: widget.onPlay,
                            child: PressableScale(
                              child: Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: primaryColor,
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.45),
                                    blurRadius: 12,
                                    offset: const Offset(0, 4),
                                  ),
                                  BoxShadow(
                                    color: primaryColor.withValues(alpha: 0.45),
                                    blurRadius: 16,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                CupertinoIcons.play_fill,
                                color: Colors.white,
                                size: 28,
                              ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              widget.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
                height: 1.32,
                letterSpacing: 0.05,
              ),
            ),
            if (widget.playCountBelow && widget.playCount != null) ...[
              const SizedBox(height: 3),
              Text(
                '${formatPlayCount(widget.playCount!)} 次播放',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12,
                ),
              ),
            ],
            if (widget.subtitle != null && widget.subtitle!.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                widget.subtitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 11.5,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
