import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';
import '../models/app_theme.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';
import '../l10n/app_strings.dart';
import '../providers/language_provider.dart';

class TitleBar extends StatefulWidget {
  const TitleBar({super.key});

  @override
  State<TitleBar> createState() => _TitleBarState();
}

class _TitleBarState extends State<TitleBar> {
  final TextEditingController _quickSearchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  bool _isSearchFocused = false;

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(() {
      if (mounted) {
        setState(() => _isSearchFocused = _searchFocus.hasFocus);
      }
    });
  }

  @override
  void dispose() {
    _quickSearchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _submitQuickSearch(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    context.read<PlayerProvider>().navigateTo('search', meta: trimmed);
    _searchFocus.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final canGoBack =
        context.select<PlayerProvider, bool>((p) => p.canGoBack);
    final canGoForward =
        context.select<PlayerProvider, bool>((p) => p.canGoForward);
    final currentNav =
        context.select<PlayerProvider, NavDestination>((p) => p.currentNav);
    final primaryColor =
        context.select<ThemeProvider, Color>((t) => t.primaryColor);
    final player = context.read<PlayerProvider>();

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanStart: (_) => windowManager.startDragging(),
      onDoubleTap: () async {
        if (await windowManager.isMaximized()) {
          windowManager.unmaximize();
        } else {
          windowManager.maximize();
        }
      },
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        decoration: BoxDecoration(
          color: Colors.transparent,
          border: Border(
            bottom: BorderSide(
              color: Colors.white.withValues(alpha: 0.045),
              width: 0.6,
            ),
          ),
        ),
        child: Row(
          children: [
            Row(
              children: [
                _NavButton(
                  icon: Icons.chevron_left_rounded,
                  enabled: canGoBack,
                  onTap: player.navigateBack,
                ),
                const SizedBox(width: 6),
                _NavButton(
                  icon: Icons.chevron_right_rounded,
                  enabled: canGoForward,
                  onTap: player.navigateForward,
                ),
              ],
            ),
            const SizedBox(width: 16),
            Flexible(
              child: Text(
                _resolveRouteTitle(currentNav),
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.1,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Spacer(),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              width: _isSearchFocused ? 290 : 230,
              height: 34,
              decoration: BoxDecoration(
                color: _isSearchFocused
                    ? Colors.white.withValues(alpha: 0.10)
                    : Colors.white.withValues(alpha: 0.055),
                borderRadius: BorderRadius.circular(17),
                border: Border.all(
                  color: _isSearchFocused
                      ? primaryColor.withValues(alpha: 0.55)
                      : Colors.white.withValues(alpha: 0.07),
                  width: 0.9,
                ),
              ),
              child: Row(
                children: [
                  const SizedBox(width: 12),
                  Icon(
                    Icons.search_rounded,
                    size: 16,
                    color: _isSearchFocused ? primaryColor : AppColors.textMuted,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _quickSearchCtrl,
                      focusNode: _searchFocus,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 12.5,
                      ),
                      cursorColor: primaryColor,
                      decoration: InputDecoration(
                        hintText: S.titleSearchHint,
                        hintStyle: TextStyle(
                          color: AppColors.textSubtle,
                          fontSize: 12.5,
                        ),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(vertical: 8),
                      ),
                      onChanged: (_) => setState(() {}),
                      onSubmitted: _submitQuickSearch,
                    ),
                  ),
                  if (!_isSearchFocused && _quickSearchCtrl.text.isEmpty)
                    Container(
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        Platform.isMacOS ? '⌘K' : 'Ctrl K',
                        style: TextStyle(
                          color: AppColors.textSubtle,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                  else if (_quickSearchCtrl.text.isNotEmpty)
                    GestureDetector(
                      onTap: () {
                        _quickSearchCtrl.clear();
                        setState(() {});
                      },
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8),
                          child: Icon(
                            Icons.close_rounded,
                            size: 14,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (Platform.isWindows || Platform.isLinux) ...[
              const SizedBox(width: 14),
              _WindowControlButton(
                icon: Icons.minimize_rounded,
                onTap: () => windowManager.minimize(),
              ),
              _WindowControlButton(
                icon: Icons.crop_square_rounded,
                onTap: () async {
                  if (await windowManager.isMaximized()) {
                    windowManager.unmaximize();
                  } else {
                    windowManager.maximize();
                  }
                },
              ),
              _WindowControlButton(
                icon: Icons.close_rounded,
                isClose: true,
                onTap: () => windowManager.close(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _resolveRouteTitle(NavDestination nav) {
    if (nav.title != null && nav.title!.isNotEmpty) {
      return nav.title!;
    }
    switch (nav.route) {
      case 'home':
        return S.listenNow;
      case 'daily':
        return S.dailyRecommend;
      case 'personalFm':
        return S.personalFm;
      case 'playlistSquare':
        return S.playlistSquare;
      case 'browse':
        return S.browseCharts;
      case 'radio':
        return S.radio;
      case 'search':
        return S.search;
      case 'history':
        return S.playHistory;
      case 'favorites':
        return S.likedMusic;
      case 'playlistDetail':
        return S.playlist;
      case 'customPlaylistDetail':
        return S.customPlaylists;
      case 'albumDetail':
        return S.album;
      case 'artistDetail':
        return S.artist;
      default:
        return 'glMusic';
    }
  }
}

class _NavButton extends StatefulWidget {
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  const _NavButton({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  @override
  State<_NavButton> createState() => _NavButtonState();
}

class _NavButtonState extends State<_NavButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    return MouseRegion(
      cursor: widget.enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.enabled ? widget.onTap : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: widget.enabled
                ? (_hover
                    ? Colors.white.withValues(alpha: 0.12)
                    : Colors.white.withValues(alpha: 0.055))
                : Colors.white.withValues(alpha: 0.02),
            shape: BoxShape.circle,
          ),
          child: Icon(
            widget.icon,
            size: 18,
            color: widget.enabled
                ? Colors.white.withValues(alpha: 0.88)
                : Colors.white.withValues(alpha: 0.2),
          ),
        ),
      ),
    );
  }
}

class _WindowControlButton extends StatefulWidget {
  final IconData icon;
  final bool isClose;
  final VoidCallback onTap;

  const _WindowControlButton({
    required this.icon,
    this.isClose = false,
    required this.onTap,
  });

  @override
  State<_WindowControlButton> createState() => _WindowControlButtonState();
}

class _WindowControlButtonState extends State<_WindowControlButton> {
  bool _isHovering = false;

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final hoverBg = widget.isClose
        ? const Color(0xFFE81123)
        : Colors.white.withValues(alpha: 0.1);

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovering = true),
      onExit: (_) => setState(() => _isHovering = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: 34,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: _isHovering ? hoverBg : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Icon(
            widget.icon,
            size: 14,
            color: _isHovering && widget.isClose ? Colors.white : Colors.white70,
          ),
        ),
      ),
    );
  }
}
