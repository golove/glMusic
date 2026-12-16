import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/app_theme.dart';
import '../models/music.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';
import '../services/rust_core_service.dart';

class Sidebar extends StatefulWidget {
  const Sidebar({super.key});

  @override
  State<Sidebar> createState() => _SidebarState();
}

class _SidebarState extends State<Sidebar> {
  final RustCoreService _core = RustCoreService();
  UserProfile? _userProfile;

  @override
  void initState() {
    super.initState();
    _checkLogin();
  }

  Future<void> _checkLogin() async {
    final profile = await _core.getLoginStatus();
    if (mounted && profile != null) {
      setState(() => _userProfile = profile);
    }
  }

  void _showLoginDialog() {
    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      builder: (ctx) => _QrLoginDialog(
        onSuccess: (profile) {
          setState(() => _userProfile = profile);
          Navigator.of(ctx).pop();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final currentRoute = player.currentNav.route;

    return Container(
      width: 232,
      decoration: BoxDecoration(
        color: AppColors.sidebarBg.withValues(alpha: 0.78),
        border: const Border(
          right: BorderSide(
            color: AppColors.borderSubtle,
            width: 0.8,
          ),
        ),
      ),
      child: Column(
        children: [
          // Top draggable window region (leaves native breathing room for macOS traffic lights)
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onPanStart: (_) => windowManager.startDragging(),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                18,
                Platform.isMacOS ? 46 : 20,
                18,
                14,
              ),
              child: Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.28),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.asset(
                        'assets/logo.png',
                        width: 30,
                        height: 30,
                        fit: BoxFit.cover,
                        filterQuality: FilterQuality.high,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'glMusic',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: const Text(
                      'STUDIO',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Main Navigation List
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              children: [
                const _SectionLabel('探索发现'),
                _NavItem(
                  title: '现在就听',
                  icon: Icons.play_circle_filled_rounded,
                  isSelected: currentRoute == 'home',
                  onTap: () => player.navigateTo('home'),
                ),
                _NavItem(
                  title: '每日推荐',
                  icon: Icons.auto_awesome_rounded,
                  isSelected: currentRoute == 'daily',
                  onTap: () => player.navigateTo('daily'),
                ),
                _NavItem(
                  title: '歌单广场',
                  icon: Icons.grid_view_rounded,
                  isSelected: currentRoute == 'playlistSquare',
                  onTap: () => player.navigateTo('playlistSquare'),
                ),
                _NavItem(
                  title: '排行榜',
                  icon: Icons.bar_chart_rounded,
                  isSelected: currentRoute == 'browse',
                  onTap: () => player.navigateTo('browse'),
                ),
                _NavItem(
                  title: '广播电台',
                  icon: Icons.podcasts_rounded,
                  isSelected: currentRoute == 'radio',
                  onTap: () => player.navigateTo('radio'),
                ),
                _NavItem(
                  title: '搜索',
                  icon: Icons.search_rounded,
                  isSelected: currentRoute == 'search',
                  onTap: () => player.navigateTo('search'),
                ),

                const SizedBox(height: 18),
                const _SectionLabel('我的资料库'),
                _NavItem(
                  title: '喜欢音乐',
                  icon: Icons.favorite_rounded,
                  isSelected: currentRoute == 'favorites',
                  badgeCount: player.favorites.isNotEmpty ? player.favorites.length : null,
                  onTap: () => player.navigateTo('favorites'),
                ),
                _NavItem(
                  title: '播放历史',
                  icon: Icons.history_rounded,
                  isSelected: currentRoute == 'history',
                  onTap: () => player.navigateTo('history'),
                ),
              ],
            ),
          ),

          // Sleek Unified Footer (Profile + Theme Swatch in one refined bar)
          Container(
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 16),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.045),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.borderSubtle, width: 0.8),
            ),
            child: Row(
              children: [
                Expanded(child: _buildUserControl()),
                const SizedBox(width: 6),
                Container(
                  width: 1,
                  height: 20,
                  color: Colors.white.withValues(alpha: 0.08),
                ),
                const SizedBox(width: 6),
                const _ThemePaletteButton(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUserControl() {
    if (_userProfile != null) {
      return Row(
        children: [
          ClipOval(
            child: CachedNetworkImage(
              imageUrl: _userProfile!.avatarUrl,
              width: 30,
              height: 30,
              fit: BoxFit.cover,
              errorWidget: (_, _, _) => Container(
                width: 30,
                height: 30,
                color: Colors.white12,
                child: const Icon(Icons.person_rounded, size: 16, color: Colors.white70),
              ),
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _userProfile!.nickname,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const Text(
                  '已登录',
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
          Tooltip(
            message: '退出登录',
            child: InkWell(
              onTap: () async {
                await _core.logout();
                if (mounted) setState(() => _userProfile = null);
              },
              borderRadius: BorderRadius.circular(6),
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.logout_rounded, size: 15, color: AppColors.textMuted),
              ),
            ),
          ),
        ],
      );
    }

    return InkWell(
      onTap: _showLoginDialog,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
        child: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.08),
              ),
              child: const Icon(Icons.person_outline_rounded, size: 16, color: Colors.white70),
            ),
            const SizedBox(width: 9),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '登录账号',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    '同步网易云歌单',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      child: Text(
        text,
        style: const TextStyle(
          color: AppColors.textSubtle,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

class _NavItem extends StatefulWidget {
  final String title;
  final IconData icon;
  final bool isSelected;
  final int? badgeCount;
  final VoidCallback onTap;

  const _NavItem({
    required this.title,
    required this.icon,
    required this.isSelected,
    this.badgeCount,
    required this.onTap,
  });

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  bool _isHovering = false;

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _isHovering = true),
        onExit: (_) => setState(() => _isHovering = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: widget.isSelected
                  ? Colors.white.withValues(alpha: 0.09)
                  : (_isHovering ? Colors.white.withValues(alpha: 0.045) : Colors.transparent),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                // Subtle left luminous accent pill for selected state
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 3,
                  height: widget.isSelected ? 16 : 0,
                  margin: const EdgeInsets.only(right: 9),
                  decoration: BoxDecoration(
                    color: theme.primaryColor,
                    borderRadius: BorderRadius.circular(2),
                    boxShadow: widget.isSelected
                        ? [
                            BoxShadow(
                              color: theme.primaryColor.withValues(alpha: 0.6),
                              blurRadius: 6,
                            ),
                          ]
                        : null,
                  ),
                ),
                Icon(
                  widget.icon,
                  size: 18,
                  color: widget.isSelected
                      ? theme.primaryColor
                      : (_isHovering ? Colors.white.withValues(alpha: 0.85) : Colors.white54),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    widget.title,
                    style: TextStyle(
                      color: widget.isSelected
                          ? AppColors.textPrimary
                          : (_isHovering ? Colors.white.withValues(alpha: 0.9) : AppColors.textSecondary),
                      fontSize: 13.5,
                      fontWeight: widget.isSelected ? FontWeight.w600 : FontWeight.w400,
                      letterSpacing: 0.1,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (widget.badgeCount != null)
                  Text(
                    '${widget.badgeCount}',
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 11,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ThemePaletteButton extends StatelessWidget {
  const _ThemePaletteButton();

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final current = themeProvider.currentTheme;

    return PopupMenuButton<AppTheme>(
      tooltip: '主题氛围 · ${current.label}',
      offset: const Offset(0, -310),
      color: AppColors.surfaceElevated,
      elevation: 16,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.borderLight, width: 0.8),
      ),
      onSelected: (theme) => themeProvider.setTheme(theme),
      itemBuilder: (ctx) => AppTheme.values.map((t) {
        final isSelected = t == current;
        return PopupMenuItem<AppTheme>(
          value: t,
          height: 46,
          child: Row(
            children: [
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: t.gradientColors,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: t.primaryColor.withValues(alpha: 0.45),
                      blurRadius: 6,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      t.label,
                      style: TextStyle(
                        color: isSelected ? Colors.white : AppColors.textSecondary,
                        fontSize: 13,
                        fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                    Text(
                      t.englishName,
                      style: const TextStyle(
                        color: AppColors.textSubtle,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
              if (isSelected)
                Icon(Icons.check_rounded, size: 16, color: t.primaryColor),
            ],
          ),
        );
      }).toList(),
      child: Container(
        width: 30,
        height: 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: themeProvider.gradientColors,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: themeProvider.primaryColor.withValues(alpha: 0.5),
                blurRadius: 6,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QrLoginDialog extends StatefulWidget {
  final ValueChanged<UserProfile> onSuccess;
  const _QrLoginDialog({required this.onSuccess});

  @override
  State<_QrLoginDialog> createState() => _QrLoginDialogState();
}

class _QrLoginDialogState extends State<_QrLoginDialog> {
  final RustCoreService _core = RustCoreService();
  String? _qrImg;
  String? _unikey;
  String _statusMessage = '正在生成安全二维码...';
  bool _isChecking = false;

  @override
  void initState() {
    super.initState();
    _startQrFlow();
  }

  Future<void> _startQrFlow() async {
    try {
      final key = await _core.getQrKey();
      _unikey = key;
      final url = await _core.createQrUrl(key);
      if (!mounted) return;
      setState(() {
        _qrImg = url;
        _statusMessage = '请使用网易云音乐 App 扫码登录';
      });
      _startPolling();
    } catch (e) {
      if (mounted) setState(() => _statusMessage = '二维码生成失败，请重试');
    }
  }

  void _startPolling() async {
    _isChecking = true;
    while (_isChecking && mounted && _unikey != null) {
      await Future.delayed(const Duration(seconds: 3));
      if (!_isChecking || !mounted) break;

      try {
        final res = await _core.checkQrStatus(_unikey!);
        final code = res['code'] as int? ?? 0;
        if (code == 800) {
          setState(() => _statusMessage = '二维码已过期，请重新打开');
          break;
        } else if (code == 802) {
          setState(() => _statusMessage = '已扫码，请在手机上点击确认');
        } else if (code == 803) {
          setState(() => _statusMessage = '登录成功，正在同步资料...');
          final profile = await _core.getLoginStatus();
          if (profile != null) {
            widget.onSuccess(profile);
          }
          break;
        }
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _isChecking = false;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    return Dialog(
      backgroundColor: Colors.transparent,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
          child: Container(
            width: 320,
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: AppColors.surfaceElevated.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppColors.borderLight, width: 0.8),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.5),
                  blurRadius: 40,
                  offset: const Offset(0, 16),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  '扫码登录网易云音乐',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  '登录后同步你的每日推荐与喜欢歌单',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
                const SizedBox(height: 22),
                Container(
                  width: 184,
                  height: 184,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: theme.primaryColor.withValues(alpha: 0.18),
                        blurRadius: 24,
                      ),
                    ],
                  ),
                  child: _qrImg != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: CachedNetworkImage(
                            imageUrl: _qrImg!,
                            fit: BoxFit.contain,
                            placeholder: (_, _) => const Center(
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                        )
                      : const Center(
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                ),
                const SizedBox(height: 18),
                Text(
                  _statusMessage,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.textMuted,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  ),
                  child: const Text('取消'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
