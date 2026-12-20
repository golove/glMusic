import 'dart:convert';
import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../models/app_theme.dart';
import '../models/music.dart';
import '../providers/custom_playlist_provider.dart';
import '../providers/download_provider.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';
import '../services/rust_core_service.dart';
import 'shared_ui.dart';
import '../l10n/app_strings.dart';
import '../providers/language_provider.dart';

class Sidebar extends StatefulWidget {
  const Sidebar({super.key});

  @override
  State<Sidebar> createState() => _SidebarState();
}

class _SidebarState extends State<Sidebar> {
  void _showLoginDialog() {
    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      builder: (ctx) => _QrLoginDialog(
        onSuccess: (profile) {
          context.read<PlayerProvider>().onLoginSuccess(profile);
          Navigator.of(ctx).pop();
        },
      ),
    );
  }

  void _showCreatePlaylistDialog() {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final accent = context.read<ThemeProvider>().primaryColor;

    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.62),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: GlassSurface(
          borderRadius: 20,
          blurSigma: 28,
          tintColor: AppColors.surfaceElevated.withValues(alpha: 0.94),
          padding: const EdgeInsets.all(22),
          child: SizedBox(
            width: 320,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  S.newPlaylist,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  S.playlistName,
                  style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13.5,
                  ),
                  cursorColor: accent,
                  decoration: InputDecoration(
                    hintText: S.playlistNameHint,
                    hintStyle: TextStyle(color: AppColors.textSubtle),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.06),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  S.playlistDescriptionOptional,
                  style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: descCtrl,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13,
                  ),
                  cursorColor: accent,
                  decoration: InputDecoration(
                    hintText: S.playlistDescriptionHint,
                    hintStyle: TextStyle(color: AppColors.textSubtle),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.06),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.textMuted,
                      ),
                      child: Text(S.cancel),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () {
                        final name = nameCtrl.text.trim();
                        if (name.isEmpty) return;
                        final created = context
                            .read<CustomPlaylistProvider>()
                            .createPlaylist(name, description: descCtrl.text);
                        Navigator.of(ctx).pop();
                        context.read<PlayerProvider>().navigateTo(
                              'customPlaylistDetail',
                              title: created.name,
                              meta: created.id,
                            );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      child: Text(S.create),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final currentNav =
        context.select<PlayerProvider, NavDestination>((p) => p.currentNav);
    final favCount =
        context.select<PlayerProvider, int>((p) => p.favorites.length);
    final downloadCount =
        context.select<DownloadProvider, int>((p) => p.count);
    final userProfile =
        context.select<PlayerProvider, UserProfile?>((p) => p.userProfile);
    final userPlaylists =
        context.select<PlayerProvider, List<Playlist>>((p) => p.userPlaylists);
    final subscribedPlaylists = context
        .select<PlayerProvider, List<Playlist>>((p) => p.subscribedPlaylists);
    final customPlaylists =
        context.watch<CustomPlaylistProvider>().playlists;

    final player = context.read<PlayerProvider>();
    final currentRoute = currentNav.route;

    final sidebarTint = context.watch<ThemeProvider>().sidebarTint;

    // Full-height edge-to-edge frosted glass: backdrop blur over the ambient
    // background, dark-grey base with ~0.3 theme colour (native recipe).
    return ClipRect(
      child: AnimatedContainer(
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeInOut,
          width: 208,
          decoration: BoxDecoration(
            color: sidebarTint,
        border: Border(
          right: BorderSide(
            color: AppColors.borderSubtle,
            width: 0.8,
          ),
        ),
      ),
      child: Column(
        children: [
          // Native sidebar has no brand row; just a drag spacer
          // below the traffic lights.
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onPanStart: (_) => windowManager.startDragging(),
            child: SizedBox(height: Platform.isMacOS ? 54 : 20),
          ),

          // Navigation List
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              children: [
                _NavItem(
                  title: S.listenNow,
                  icon: Icons.play_circle_filled_rounded,
                  isSelected: currentRoute == 'home',
                  onTap: () => player.navigateTo('home'),
                ),
                _NavItem(
                  title: S.personalFm,
                  icon: Icons.sensors_rounded,
                  isSelected: currentRoute == 'personalFm',
                  onTap: () => player.navigateTo('personalFm'),
                ),
                _NavItem(
                  title: S.dailyRecommend,
                  icon: Icons.calendar_month_rounded,
                  isSelected: currentRoute == 'daily',
                  onTap: () => player.navigateTo('daily'),
                ),
                _NavItem(
                  title: S.playlistSquare,
                  icon: Icons.grid_view_rounded,
                  isSelected: currentRoute == 'playlistSquare',
                  onTap: () => player.navigateTo('playlistSquare'),
                ),
                _NavItem(
                  title: S.browseCharts,
                  icon: Icons.bar_chart_rounded,
                  isSelected: currentRoute == 'browse',
                  onTap: () => player.navigateTo('browse'),
                ),
                _NavItem(
                  title: S.radio,
                  icon: Icons.podcasts_rounded,
                  isSelected: currentRoute == 'radio',
                  onTap: () => player.navigateTo('radio'),
                ),
                _NavItem(
                  title: S.search,
                  icon: Icons.search_rounded,
                  isSelected: currentRoute == 'search',
                  onTap: () => player.navigateTo('search'),
                ),

                const SizedBox(height: 16),
                _SectionLabel(S.myLibrary),
                _NavItem(
                  title: S.playHistory,
                  icon: Icons.history_rounded,
                  isSelected: currentRoute == 'history',
                  onTap: () => player.navigateTo('history'),
                ),
                _NavItem(
                  title: S.albums,
                  icon: Icons.album_rounded,
                  isSelected: currentRoute == 'albums',
                  onTap: () => player.navigateTo('albums'),
                ),
                _NavItem(
                  title: S.likedMusic,
                  icon: Icons.favorite_rounded,
                  isSelected: currentRoute == 'favorites',
                  badgeCount: favCount > 0 ? favCount : null,
                  onTap: () => player.navigateTo('favorites'),
                ),
                _NavItem(
                  title: S.localAndDownloads,
                  icon: Icons.arrow_circle_down_rounded,
                  isSelected: currentRoute == 'downloads',
                  badgeCount: downloadCount > 0 ? downloadCount : null,
                  onTap: () => player.navigateTo('downloads'),
                ),

                // Custom Local Playlists
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
                  child: Row(
                    children: [
                      Text(
                        S.customPlaylists,
                        style: TextStyle(
                          color: AppColors.textSubtle,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.6,
                        ),
                      ),
                      const Spacer(),
                      Tooltip(
                        message: S.newPlaylist,
                        child: InkWell(
                          onTap: _showCreatePlaylistDialog,
                          borderRadius: BorderRadius.circular(6),
                          child: Padding(
                            padding: EdgeInsets.all(2),
                            child: Icon(
                              Icons.add_rounded,
                              size: 15,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                for (final cp in customPlaylists)
                  _PlaylistNavItem(
                    title: cp.name,
                    coverUrl: cp.coverUrl ?? '',
                    isSelected: currentRoute == 'customPlaylistDetail' &&
                        currentNav.meta == cp.id,
                    onTap: () => player.navigateTo(
                      'customPlaylistDetail',
                      title: cp.name,
                      meta: cp.id,
                    ),
                    onDelete: () {
                      if (currentRoute == 'customPlaylistDetail' &&
                          currentNav.meta == cp.id) {
                        player.navigateTo('home');
                      }
                      context.read<CustomPlaylistProvider>().deletePlaylist(cp.id);
                    },
                  ),

                // Cloud User Playlists
                if (userPlaylists.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _SectionLabel(S.createdPlaylists),
                  for (final pl in userPlaylists)
                    _PlaylistNavItem(
                      title: pl.name,
                      coverUrl: pl.coverImgUrl,
                      isSelected: currentRoute == 'playlistDetail' &&
                          currentNav.id == pl.id,
                      onTap: () => player.navigateTo(
                        'playlistDetail',
                        id: pl.id,
                        title: pl.name,
                        meta: pl,
                      ),
                    ),
                ],
                if (subscribedPlaylists.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _SectionLabel(S.savedPlaylists),
                  for (final pl in subscribedPlaylists)
                    _PlaylistNavItem(
                      title: pl.name,
                      coverUrl: pl.coverImgUrl,
                      isSelected: currentRoute == 'playlistDetail' &&
                          currentNav.id == pl.id,
                      onTap: () => player.navigateTo(
                        'playlistDetail',
                        id: pl.id,
                        title: pl.name,
                        meta: pl,
                      ),
                    ),
                ],
              ],
            ),
          ),

          // Bottom fade: nav/content dissolves into the footer glass
          // instead of stopping at a hard edge (native bottom effect).
          IgnorePointer(
            child: Container(
              height: 38,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    sidebarTint.withValues(alpha: 0.0),
                    sidebarTint.withValues(alpha: 0.55),
                  ],
                ),
              ),
            ),
          ),
          // Footer (native layout): account card on top, then a row of
          // language / theme / FM pills.
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceHover,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: _buildUserControl(player, userProfile),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    SizedBox(width: 56, child: _LanguageToggleButton()),
                    const SizedBox(width: 8),
                    Expanded(child: _ThemePaletteButton()),
                    const SizedBox(width: 8),
                    _FmPillButton(
                      onTap: () => player.navigateTo('sourceSettings'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
          ),
        ),
    );
  }

  Widget _buildUserControl(PlayerProvider player, UserProfile? userProfile) {
    if (userProfile != null) {
      return Row(
        children: [
          ClipOval(
            child: CoverImage(
              url: userProfile.avatarUrl,
              size: 36,
              borderRadius: 18,
              placeholderIcon: Icons.person_rounded,
              showBorder: false,
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  userProfile.nickname,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  S.neteaseMusic,
                  style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          Tooltip(
            message: S.logOut,
            child: InkWell(
              onTap: () => player.logout(),
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: EdgeInsets.all(4),
                child: Icon(
                  Icons.logout_rounded,
                  size: 15,
                  color: AppColors.textMuted,
                ),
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
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.surfaceHover,
              ),
              child: Icon(
                Icons.person_outline_rounded,
                size: 19,
                color: AppColors.textMuted,
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    S.logInNetease,
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    S.syncPlaylistsAndLikes,
                    style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: AppColors.textSubtle,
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
    context.watch<LanguageProvider>();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      child: Text(
        text,
        style: TextStyle(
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
    context.watch<LanguageProvider>();
    final primaryColor =
        context.select<ThemeProvider, Color>((t) => t.primaryColor);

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
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: widget.isSelected
                  ? AppColors.textPrimary.withValues(alpha: 0.09)
                  : (_isHovering
                      ? AppColors.textPrimary.withValues(alpha: 0.045)
                      : Colors.transparent),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(
                  widget.icon,
                  size: 19,
                  color: primaryColor,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.title,
                    style: TextStyle(
                      color: widget.isSelected
                          ? AppColors.textPrimary
                          : (_isHovering
                              ? AppColors.textPrimary.withValues(alpha: 0.9)
                              : AppColors.textSecondary),
                      fontSize: 13,
                      fontWeight:
                          widget.isSelected ? FontWeight.w600 : FontWeight.w400,
                      letterSpacing: 0.1,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (widget.badgeCount != null)
                  Text(
                    '${widget.badgeCount}',
                    style: TextStyle(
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

class _PlaylistNavItem extends StatefulWidget {
  final String title;
  final String coverUrl;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  const _PlaylistNavItem({
    required this.title,
    required this.coverUrl,
    required this.isSelected,
    required this.onTap,
    this.onDelete,
  });

  @override
  State<_PlaylistNavItem> createState() => _PlaylistNavItemState();
}

class _PlaylistNavItemState extends State<_PlaylistNavItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final primaryColor =
        context.select<ThemeProvider, Color>((t) => t.primaryColor);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          onSecondaryTapDown: widget.onDelete != null
              ? (details) async {
                  final pos = details.globalPosition;
                  final res = await showMenu<String>(
                    context: context,
                    position: RelativeRect.fromLTRB(
                      pos.dx,
                      pos.dy,
                      pos.dx,
                      pos.dy,
                    ),
                    color: AppColors.surfaceElevated,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: BorderSide(
                        color: AppColors.borderLight,
                        width: 0.8,
                      ),
                    ),
                    items: [
                      PopupMenuItem(
                        value: 'delete',
                        height: 34,
                        child: Row(
                          children: [
                            Icon(
                              Icons.delete_outline_rounded,
                              size: 15,
                              color: Colors.redAccent,
                            ),
                            SizedBox(width: 8),
                            Text(
                              S.deletePlaylist,
                              style: TextStyle(
                                color: Colors.redAccent,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                  if (res == 'delete') widget.onDelete!();
                }
              : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: widget.isSelected
                  ? primaryColor.withValues(alpha: 0.16)
                  : (_hover
                      ? AppColors.textPrimary.withValues(alpha: 0.045)
                      : Colors.transparent),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Row(
              children: [
                CoverImage(
                  url: widget.coverUrl,
                  size: 20,
                  borderRadius: 4,
                  placeholderIcon: Icons.queue_music_rounded,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    widget.title,
                    style: TextStyle(
                      color: widget.isSelected
                          ? AppColors.textPrimary
                          : (_hover
                              ? AppColors.textPrimary
                              : AppColors.textSecondary),
                      fontSize: 12.5,
                      fontWeight:
                          widget.isSelected ? FontWeight.w600 : FontWeight.w400,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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

/// Sidebar footer language switch: shows EN in the Chinese UI and
/// 中 in the English UI (the language you switch to).
class _LanguageToggleButton extends StatelessWidget {
  const _LanguageToggleButton();

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageProvider>();
    final s = language.s;
    return Tooltip(
      message: s.switchLanguageTooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: language.toggle,
          child: Container(
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.surfaceHover,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.language_rounded,
                    size: 16, color: AppColors.textSecondary),
                const SizedBox(width: 6),
                Text(
                  s.languageButtonLabel,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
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

class _ThemePaletteButton extends StatefulWidget {
  const _ThemePaletteButton();

  @override
  State<_ThemePaletteButton> createState() => _ThemePaletteButtonState();
}

class _ThemePaletteButtonState extends State<_ThemePaletteButton> {
  final LayerLink _link = LayerLink();
  OverlayEntry? _entry;

  @override
  void dispose() {
    _removePopover();
    super.dispose();
  }

  void _removePopover() {
    _entry?.remove();
    _entry = null;
  }

  void _togglePopover() {
    if (_entry != null) {
      _removePopover();
      return;
    }
    final overlay = Overlay.of(context);
    _entry = OverlayEntry(
      builder: (ctx) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _removePopover,
              child: const SizedBox.expand(),
            ),
          ),
          CompositedTransformFollower(
            link: _link,
            targetAnchor: Alignment.topLeft,
            followerAnchor: Alignment.bottomLeft,
            offset: const Offset(-76, -12),
            child: Material(
              color: Colors.transparent,
              child: _ThemePickerGridPopover(onSelect: _removePopover),
            ),
          ),
        ],
      ),
    );
    overlay.insert(_entry!);
  }

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final themeProvider = context.watch<ThemeProvider>();
    final current = themeProvider.currentTheme;

    return CompositedTransformTarget(
      link: _link,
      child: Tooltip(
        message: S.themeTooltip(current.label),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: _togglePopover,
            child: Container(
              height: 38,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: AppColors.surfaceHover,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 13,
                    height: 13,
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
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      current.label,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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

class _FmPillButton extends StatelessWidget {
  final VoidCallback onTap;
  const _FmPillButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 40,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.surfaceHover,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            Icons.sensors_rounded,
            size: 18,
            color: AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _ThemePickerGridPopover extends StatelessWidget {
  final VoidCallback onSelect;
  const _ThemePickerGridPopover({required this.onSelect});

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final themeProvider = context.watch<ThemeProvider>();
    final current = themeProvider.currentTheme;

    return GlassSurface(
      borderRadius: 18,
      blurSigma: 32,
      tintColor: AppColors.surfaceElevated.withValues(alpha: 0.94),
      padding: const EdgeInsets.all(16),
      child: SizedBox(
        width: 324,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.palette_rounded, size: 17, color: current.primaryColor),
                const SizedBox(width: 8),
                Text(
                  S.personalizeTheme,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Text(
                  current.label,
                  style: TextStyle(
                    color: current.primaryColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              S.personalizeThemeHint,
              style: TextStyle(color: AppColors.textMuted, fontSize: 11),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _ModeChip(
                    icon: Icons.light_mode_rounded,
                    label: S.isEn ? 'Light' : '亮色',
                    selected: themeProvider.isLight,
                    accent: current.primaryColor,
                    onTap: () {
                      onSelect();
                      themeProvider.setLight(true);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ModeChip(
                    icon: Icons.dark_mode_rounded,
                    label: S.isEn ? 'Dark' : '暗色',
                    selected: !themeProvider.isLight,
                    accent: current.primaryColor,
                    onTap: () {
                      onSelect();
                      themeProvider.setLight(false);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 2.55,
              children: AppTheme.values.map((t) {
                final isSelected = t == current;
                return MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () {
                      themeProvider.setTheme(t);
                      onSelect();
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? t.primaryColor.withValues(alpha: 0.14)
                            : Colors.white.withValues(alpha: 0.045),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: isSelected
                              ? t.primaryColor
                              : Colors.white.withValues(alpha: 0.08),
                          width: isSelected ? 1.3 : 0.7,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: t.gradientColors,
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: t.primaryColor.withValues(alpha: 0.35),
                                  blurRadius: 5,
                                ),
                              ],
                            ),
                            child: isSelected
                                ? const Icon(
                                    Icons.check_rounded,
                                    size: 13,
                                    color: Colors.white,
                                  )
                                : null,
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  t.label,
                                  style: TextStyle(
                                    color: isSelected
                                        ? t.primaryColor
                                        : AppColors.textPrimary,
                                    fontSize: 12.5,
                                    fontWeight: isSelected
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                  ),
                                ),
                                Text(
                                  t.secondaryName,
                                  style: TextStyle(
                                    color: AppColors.textSubtle,
                                    fontSize: 9.5,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}

enum _QrStatus {
  generating,
  scan,
  generateFailed,
  expired,
  scanned,
  syncing,
  syncFailed,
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
  _QrStatus _status = _QrStatus.generating;

  String get _statusText {
    switch (_status) {
      case _QrStatus.generating:
        return S.qrGenerating;
      case _QrStatus.scan:
        return S.qrScanHint;
      case _QrStatus.generateFailed:
        return S.qrGenerateFailed;
      case _QrStatus.expired:
        return S.qrExpired;
      case _QrStatus.scanned:
        return S.qrScanned;
      case _QrStatus.syncing:
        return S.qrSyncing;
      case _QrStatus.syncFailed:
        return S.qrSyncFailed;
    }
  }
  bool _isExpired = false;
  bool _isChecking = false;

  @override
  void initState() {
    super.initState();
    _startQrFlow();
  }

  Future<void> _startQrFlow() async {
    _isChecking = false;
    if (mounted) {
      setState(() {
        _qrImg = null;
        _isExpired = false;
        _status = _QrStatus.generating;
      });
    }
    try {
      final key = await _core.getQrKey();
      _unikey = key;
      final url = await _core.createQrUrl(key);
      if (!mounted) return;
      setState(() {
        _qrImg = url;
        _status = _QrStatus.scan;
      });
      _startPolling();
    } catch (e) {
      debugPrint('[QrLogin] flow failed: $e');
      if (mounted) {
        setState(() {
          _isExpired = true;
          _status = _QrStatus.generateFailed;
        });
      }
    }
  }

  void _startPolling() async {
    _isChecking = true;
    while (_isChecking && mounted && _unikey != null) {
      await Future.delayed(const Duration(seconds: 3));
      if (!_isChecking || !mounted) break;

      try {
        final res = await _core.checkQrStatus(_unikey!);
        final code = (res['code'] as num?)?.toInt() ?? 0;
        debugPrint('[QrLogin] check code=$code'); 
        if (code == 800) {
          setState(() {
            _isExpired = true;
            _status = _QrStatus.expired;
          });
          break;
        } else if (code == 802) {
          setState(() => _status = _QrStatus.scanned);
        } else if (code == 803) {
          setState(() => _status = _QrStatus.syncing);
          // Cookie is saved by the core on 803; profile can lag a
          // moment. Retry instead of leaving the dialog stuck.
          UserProfile? profile;
          for (var i = 0; i < 5 && profile == null; i++) {
            profile = await _core.getLoginStatus();
            if (profile == null) {
              await Future.delayed(const Duration(seconds: 1));
            }
          }
          if (profile != null && mounted) {
            widget.onSuccess(profile);
          } else if (mounted) {
            debugPrint('[QrLogin] 803 but profile still null');
            setState(() {
              _isExpired = true;
              _status = _QrStatus.syncFailed;
            });
          }
          break;
        }
      } catch (e) {
        debugPrint('[QrLogin] check failed: $e');
      }
    }
  }

  @override
  void dispose() {
    _isChecking = false;
    super.dispose();
  }

  Widget _buildQrImage() {
    final src = _qrImg;
    if (src == null || src.isEmpty) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    if (src.startsWith('data:image')) {
      final commaIdx = src.indexOf(',');
      if (commaIdx != -1) {
        final bytes = base64Decode(src.substring(commaIdx + 1));
        return Image.memory(bytes, fit: BoxFit.contain);
      }
    }
    // src is the QR content URL (qrurl / locally built login URL),
    // not an image: render the QR code locally like the native
    // client does with CIQRCodeGenerator. Loading it as a network
    // image left the dialog spinning forever.
    return QrImageView(
      data: src,
      version: QrVersions.auto,
      size: 164,
      backgroundColor: Colors.white,
      eyeStyle: const QrEyeStyle(
        eyeShape: QrEyeShape.square,
        color: Colors.black,
      ),
      dataModuleStyle: const QrDataModuleStyle(
        dataModuleShape: QrDataModuleShape.square,
        color: Colors.black,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final accent = context.select<ThemeProvider, Color>((t) => t.primaryColor);
    return Dialog(
      backgroundColor: Colors.transparent,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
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
                Text(
                  S.qrLoginTitle,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  S.qrLoginSubtitle,
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
                const SizedBox(height: 22),
                Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 184,
                      height: 184,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: accent.withValues(alpha: 0.18),
                            blurRadius: 24,
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: _buildQrImage(),
                      ),
                    ),
                    if (_isExpired)
                      Container(
                        width: 184,
                        height: 184,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Center(
                          child: PrimaryPillButton(
                            icon: Icons.refresh_rounded,
                            label: S.refreshQrCode,
                            color: accent,
                            onPressed: _startQrFlow,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  _statusText,
                  style: TextStyle(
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 8,
                    ),
                  ),
                  child: Text(S.cancel),
                ),
              ],
            ),
          ),
      ),
    );
  }
}


class _ModeChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;
  const _ModeChip({
    required this.icon,
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 38,
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: 0.14)
                : AppColors.surfaceHover,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: selected ? accent : AppColors.borderLight,
              width: selected ? 1.3 : 0.7,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon,
                  size: 16,
                  color: selected ? accent : AppColors.textSecondary),
              const SizedBox(width: 7),
              Text(
                label,
                style: TextStyle(
                  color: selected ? accent : AppColors.textPrimary,
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
