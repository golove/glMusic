import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../components/hover_play_card.dart';
import '../models/app_theme.dart';
import '../models/music.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';
import '../services/rust_core_service.dart';

class HomeView extends StatefulWidget {
  const HomeView({super.key});

  @override
  State<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<HomeView> {
  final RustCoreService _core = RustCoreService();

  List<BannerItem> _banners = [];
  List<Playlist> _playlists = [];
  List<Song> _newSongs = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      await _core.init();
      final results = await Future.wait([
        _core.getBanners(),
        _core.getPersonalizedPlaylists(limit: 12),
        _core.getPersonalizedNewsongs(limit: 12),
      ]);

      if (mounted) {
        setState(() {
          _banners = results[0] as List<BannerItem>;
          _playlists = results[1] as List<Playlist>;
          _newSongs = results[2] as List<Song>;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _greetingText() {
    final hour = DateTime.now().hour;
    if (hour < 6) return '夜深了';
    if (hour < 11) return '上午好';
    if (hour < 14) return '中午好';
    if (hour < 18) return '下午好';
    return '晚上好';
  }

  String _todaySubtitle() {
    final now = DateTime.now();
    const weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    final wd = weekdays[(now.weekday - 1).clamp(0, 6)];
    return '${now.month}月${now.day}日 $wd · 为你臻选高解析音乐';
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();

    if (_isLoading) {
      return Center(
        child: CircularProgressIndicator(
          strokeWidth: 2.2,
          valueColor: AlwaysStoppedAnimation<Color>(theme.primaryColor),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 22, 32, 120),
      children: [
        // 1. Editorial Greeting Header
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _greetingText(),
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 30,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.6,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _todaySubtitle(),
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 13,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),

        const SizedBox(height: 24),

        // 2. Editorial Bento Spotlight Row (Daily Mix + New Releases Quick Play)
        _buildBentoSpotlight(theme),

        const SizedBox(height: 30),

        // 3. Optional Promotional Banners
        if (_banners.isNotEmpty) ...[
          _buildBanners(theme),
          const SizedBox(height: 32),
        ],

        // 4. Recommended Playlists Section
        _buildSectionTitle(
          '推荐歌单',
          subtitle: '精选口碑收藏',
          onMore: () => context.read<PlayerProvider>().navigateTo('playlistSquare'),
        ),
        const SizedBox(height: 16),
        _buildPlaylistsGrid(),

        const SizedBox(height: 36),

        // 5. Latest Music Section
        _buildSectionTitle(
          '最新音乐',
          subtitle: '即刻聆听新声',
        ),
        const SizedBox(height: 16),
        _buildNewSongsGrid(),
      ],
    );
  }

  Widget _buildBentoSpotlight(ThemeProvider theme) {
    final player = context.read<PlayerProvider>();
    final now = DateTime.now();
    const months = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
    final monthStr = months[(now.month - 1).clamp(0, 11)];
    final dailyCover = _playlists.isNotEmpty ? _playlists.first.coverImgUrl : '';
    final previewCovers = _newSongs
        .map((s) => s.album.picUrl)
        .where((u) => u.isNotEmpty)
        .take(3)
        .toList();

    return SizedBox(
      height: 168,
      child: Row(
        children: [
          // Left Card: Daily Mix Hero
          Expanded(
            flex: 5,
            child: _BentoCard(
              onTap: () => player.navigateTo('daily'),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  theme.primaryColor.withValues(alpha: 0.34),
                  theme.currentTheme.ambientDeep.withValues(alpha: 0.85),
                  const Color(0xFF14151D),
                ],
                stops: const [0.0, 0.55, 1.0],
              ),
              backgroundImageUrl: dailyCover,
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Row(
                  children: [
                    // Crisp Frosted Calendar Tile
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                        child: Container(
                          width: 82,
                          height: 82,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.2),
                              width: 0.8,
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                monthStr,
                                style: TextStyle(
                                  color: theme.highlightColor,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.2,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                '${now.day}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 32,
                                  fontWeight: FontWeight.w800,
                                  height: 1.05,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(width: 20),

                    // Copy
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'DAILY MIX',
                            style: TextStyle(
                              color: theme.highlightColor.withValues(alpha: 0.8),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.4,
                            ),
                          ),
                          const SizedBox(height: 5),
                          const Text(
                            '每日推荐',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '根据你的音乐品味定制 · 每天 06:00 更新',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.65),
                              fontSize: 12,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),

                    // Direct Action Button
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.3),
                            blurRadius: 14,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        color: Color(0xFF0A0A0E),
                        size: 26,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          const SizedBox(width: 18),

          // Right Card: New Releases Instant Radio
          Expanded(
            flex: 4,
            child: _BentoCard(
              onTap: () {
                if (_newSongs.isNotEmpty) {
                  player.playSong(_newSongs[0], newQueue: _newSongs, index: 0);
                } else {
                  player.navigateTo('browse');
                }
              },
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  const Color(0xFF1F2230),
                  const Color(0xFF13141C),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'FRESH PICKS',
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.4,
                            ),
                          ),
                          const SizedBox(height: 5),
                          const Text(
                            '新歌速递',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 21,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            _newSongs.isNotEmpty
                                ? '一键连播 ${_newSongs.length} 首精选新曲'
                                : '探索全站热门榜单与新作',
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    // Overlapping Mini Album Art Collage
                    SizedBox(
                      width: 112,
                      height: 82,
                      child: previewCovers.isEmpty
                          ? Container(
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Icon(
                                Icons.library_music_rounded,
                                color: theme.primaryColor,
                                size: 32,
                              ),
                            )
                          : Stack(
                              alignment: Alignment.centerRight,
                              children: [
                                for (int i = previewCovers.length - 1; i >= 0; i--)
                                  Positioned(
                                    right: i * 18.0,
                                    child: Container(
                                      width: 72 - (i * 5.0),
                                      height: 72 - (i * 5.0),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: Colors.white.withValues(alpha: 0.16),
                                          width: 0.9,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(alpha: 0.45),
                                            blurRadius: 12,
                                            offset: const Offset(0, 4),
                                          ),
                                        ],
                                      ),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(11),
                                        child: CachedNetworkImage(
                                          imageUrl: previewCovers[i],
                                          fit: BoxFit.cover,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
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

  Widget _buildBanners(ThemeProvider theme) {
    final player = context.read<PlayerProvider>();

    return SizedBox(
      height: 168,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _banners.length,
        separatorBuilder: (_, _) => const SizedBox(width: 16),
        itemBuilder: (ctx, index) {
          final banner = _banners[index];
          return MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () async {
                if (banner.targetId == null || banner.targetId == 0) return;
                if (banner.targetType == 1) {
                  try {
                    final songs = await _core.getSongDetail([banner.targetId!]);
                    if (songs.isNotEmpty) {
                      player.playSong(songs[0]);
                    }
                  } catch (_) {}
                } else if (banner.targetType == 10) {
                  player.navigateTo('albumDetail', id: banner.targetId!);
                } else if (banner.targetType == 1000) {
                  player.navigateTo('playlistDetail', id: banner.targetId!);
                }
              },
              child: Container(
                width: 420,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.borderSubtle, width: 0.8),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.3),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CachedNetworkImage(
                        imageUrl: banner.imageUrl,
                        fit: BoxFit.cover,
                      ),
                      Positioned(
                        right: 12,
                        bottom: 12,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                              decoration: BoxDecoration(
                                color: theme.primaryColor.withValues(alpha: 0.85),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                banner.typeTitle,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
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
          );
        },
      ),
    );
  }

  Widget _buildSectionTitle(String title, {String? subtitle, VoidCallback? onMore}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(width: 10),
          Text(
            subtitle,
            style: const TextStyle(
              color: AppColors.textSubtle,
              fontSize: 12,
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
        const Spacer(),
        if (onMore != null)
          InkWell(
            onTap: onMore,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: Row(
                children: [
                  Text(
                    '查看更多',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.55),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: Colors.white.withValues(alpha: 0.45),
                    size: 16,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPlaylistsGrid() {
    final player = context.read<PlayerProvider>();

    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = (constraints.maxWidth / 172).floor().clamp(4, 6);

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 20,
            mainAxisSpacing: 24,
            childAspectRatio: 0.76,
          ),
          itemCount: _playlists.length,
          itemBuilder: (ctx, index) {
            final playlist = _playlists[index];
            return HoverPlayCard(
              title: playlist.name,
              imageUrl: playlist.coverImgUrl,
              playCount: playlist.playCount,
              onTap: () {
                player.navigateTo('playlistDetail', id: playlist.id, meta: playlist);
              },
              onPlay: () async {
                try {
                  final (_, songs) = await _core.getPlaylistDetail(playlist.id);
                  if (songs.isNotEmpty) {
                    player.playSong(songs[0], newQueue: songs, index: 0);
                  }
                } catch (_) {}
              },
            );
          },
        );
      },
    );
  }

  Widget _buildNewSongsGrid() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = (constraints.maxWidth / 290).floor().clamp(2, 3);

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 14,
            mainAxisSpacing: 10,
            mainAxisExtent: 66,
          ),
          itemCount: _newSongs.length,
          itemBuilder: (ctx, index) {
            return _NewSongTile(
              song: _newSongs[index],
              queue: _newSongs,
              index: index,
            );
          },
        );
      },
    );
  }
}

class _BentoCard extends StatefulWidget {
  final VoidCallback onTap;
  final Gradient gradient;
  final String? backgroundImageUrl;
  final Widget child;

  const _BentoCard({
    required this.onTap,
    required this.gradient,
    this.backgroundImageUrl,
    required this.child,
  });

  @override
  State<_BentoCard> createState() => _BentoCardState();
}

class _BentoCardState extends State<_BentoCard> {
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
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(0, _hover ? -3.0 : 0.0, 0),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: _hover ? 0.45 : 0.28),
                blurRadius: _hover ? 26 : 16,
                offset: Offset(0, _hover ? 10 : 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (widget.backgroundImageUrl != null && widget.backgroundImageUrl!.isNotEmpty)
                  Opacity(
                    opacity: 0.22,
                    child: ImageFiltered(
                      imageFilter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                      child: CachedNetworkImage(
                        imageUrl: widget.backgroundImageUrl!,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                DecoratedBox(
                  decoration: BoxDecoration(gradient: widget.gradient),
                ),
                widget.child,
                IgnorePointer(
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: _hover ? 0.18 : 0.09),
                        width: 0.8,
                      ),
                    ),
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

class _NewSongTile extends StatefulWidget {
  final Song song;
  final List<Song> queue;
  final int index;

  const _NewSongTile({
    required this.song,
    required this.queue,
    required this.index,
  });

  @override
  State<_NewSongTile> createState() => _NewSongTileState();
}

class _NewSongTileState extends State<_NewSongTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final theme = context.watch<ThemeProvider>();
    final isCurrent = player.currentSong?.id == widget.song.id;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: () => player.playSong(widget.song, newQueue: widget.queue, index: widget.index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: isCurrent
                ? theme.primaryColor.withValues(alpha: 0.14)
                : (_hover ? Colors.white.withValues(alpha: 0.07) : Colors.white.withValues(alpha: 0.03)),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isCurrent
                  ? theme.primaryColor.withValues(alpha: 0.32)
                  : Colors.white.withValues(alpha: _hover ? 0.09 : 0.045),
              width: 0.7,
            ),
          ),
          child: Row(
            children: [
              // Cover with hover play overlay
              SizedBox(
                width: 48,
                height: 48,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CachedNetworkImage(
                        imageUrl: widget.song.album.picUrl,
                        fit: BoxFit.cover,
                        errorWidget: (_, _, _) => Container(color: Colors.white10),
                      ),
                      AnimatedOpacity(
                        duration: const Duration(milliseconds: 150),
                        opacity: _hover || isCurrent ? 1.0 : 0.0,
                        child: Container(
                          color: Colors.black.withValues(alpha: 0.45),
                          child: Icon(
                            isCurrent && player.isPlaying
                                ? Icons.graphic_eq_rounded
                                : Icons.play_arrow_rounded,
                            color: isCurrent ? theme.primaryColor : Colors.white,
                            size: 22,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(width: 12),

              // Title & Artist
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.song.name,
                      style: TextStyle(
                        color: isCurrent ? theme.primaryColor : AppColors.textPrimary,
                        fontSize: 13.5,
                        fontWeight: isCurrent ? FontWeight.w600 : FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      widget.song.artistText,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11.5,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),

              if (widget.song.duration > 0)
                Padding(
                  padding: const EdgeInsets.only(left: 8, right: 4),
                  child: Text(
                    widget.song.durationText,
                    style: const TextStyle(
                      color: AppColors.textSubtle,
                      fontSize: 11,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
