import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';
import '../models/app_theme.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';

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
    final player = context.watch<PlayerProvider>();
    final theme = context.watch<ThemeProvider>();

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
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        decoration: BoxDecoration(
          color: Colors.transparent,
          border: Border(
            bottom: BorderSide(
              color: Colors.white.withValues(alpha: 0.04),
              width: 0.6,
            ),
          ),
        ),
        child: Row(
          children: [
            // Back / Forward Navigation Pills
            Row(
              children: [
                _NavButton(
                  icon: Icons.chevron_left_rounded,
                  enabled: player.canGoBack,
                  onTap: player.navigateBack,
                ),
                const SizedBox(width: 6),
                _NavButton(
                  icon: Icons.chevron_right_rounded,
                  enabled: player.canGoForward,
                  onTap: player.navigateForward,
                ),
              ],
            ),

            const SizedBox(width: 16),

            // Current Route Breadcrumb
            Text(
              _resolveRouteTitle(player.currentNav.route),
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 13,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.1,
              ),
            ),

            const Spacer(),

            // Sleek Global Quick Search Input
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
                      ? theme.primaryColor.withValues(alpha: 0.55)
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
                    color: _isSearchFocused ? theme.primaryColor : AppColors.textMuted,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _quickSearchCtrl,
                      focusNode: _searchFocus,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 12.5,
                      ),
                      cursorColor: theme.primaryColor,
                      decoration: const InputDecoration(
                        hintText: '搜索音乐、歌手、专辑...',
                        hintStyle: TextStyle(
                          color: AppColors.textSubtle,
                          fontSize: 12.5,
                        ),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(vertical: 8),
                      ),
                      onSubmitted: _submitQuickSearch,
                    ),
                  ),
                  if (!_isSearchFocused && _quickSearchCtrl.text.isEmpty)
                    Container(
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        Platform.isMacOS ? '⌘K' : 'Ctrl K',
                        style: const TextStyle(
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
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 8),
                        child: Icon(Icons.close_rounded, size: 14, color: AppColors.textMuted),
                      ),
                    ),
                ],
              ),
            ),

            // Windows / Linux Window Controls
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

  String _resolveRouteTitle(String route) {
    switch (route) {
      case 'home':
        return '现在就听';
      case 'daily':
        return '每日推荐';
      case 'playlistSquare':
        return '歌单广场';
      case 'browse':
        return '排行榜';
      case 'radio':
        return '广播电台';
      case 'search':
        return '搜索';
      case 'history':
        return '播放历史';
      case 'favorites':
        return '喜欢音乐';
      case 'playlistDetail':
        return '歌单';
      case 'albumDetail':
        return '专辑';
      case 'artistDetail':
        return '艺人';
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
