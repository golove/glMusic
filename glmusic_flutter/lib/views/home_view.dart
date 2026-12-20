import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../components/hover_play_card.dart';
import '../components/shared_ui.dart';
import '../models/app_theme.dart';
import '../models/music.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';
import '../services/rust_core_service.dart';
import '../l10n/app_strings.dart';
import '../providers/language_provider.dart';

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
  List<Artist> _topArtists = [];
  List<Album> _newAlbums = [];
  List<Playlist> _toplists = [];
  bool _isLoading = true;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _hydrateFromCacheAndLoad();
    _loadExtraSections();
  }

  Future<void> _loadExtraSections() async {
    try {
      await _core.init();
      final results = await Future.wait([
        _core.getTopArtists(limit: 12),
        _core.getNewAlbums(limit: 12),
        _core.getToplists(),
      ]);
      if (mounted) {
        setState(() {
          _topArtists = results[0] as List<Artist>;
          _newAlbums = results[1] as List<Album>;
          _toplists = (results[2] as List<Playlist>).take(12).toList();
        });
      }
    } catch (_) {}
  }

  void _hydrateFromCacheAndLoad() {
    final cachedBanners = _core.cache.getSync<List<BannerItem>>('banners');
    final cachedPlaylists =
        _core.cache.getSync<List<Playlist>>('personalized_pl_12');
    final cachedSongs = _core.cache.getSync<List<Song>>('personalized_ns_12');

    if (cachedBanners != null &&
        cachedPlaylists != null &&
        cachedSongs != null) {
      _banners = cachedBanners;
      _playlists = cachedPlaylists;
      _newSongs = cachedSongs;
      _isLoading = false;
      return;
    }
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _hasError = false;
    });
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
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _hasError = _playlists.isEmpty && _newSongs.isEmpty;
        });
      }
    }
  }

  String _greetingText() => S.greeting(DateTime.now().hour);

  String _todaySubtitle() => S.todaySubtitle(DateTime.now());

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final theme = context.watch<ThemeProvider>();

    if (_isLoading) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(32, 2, 32, 120),
        children: const [
          ShimmerBox(width: 140, height: 34, borderRadius: 8),
          SizedBox(height: 8),
          ShimmerBox(width: 220, height: 14, borderRadius: 6),
          SizedBox(height: 24),
          Row(
            children: [
              Expanded(flex: 5, child: ShimmerBox(height: 164, borderRadius: 20)),
              SizedBox(width: 18),
              Expanded(flex: 4, child: ShimmerBox(height: 164, borderRadius: 20)),
            ],
          ),
          SizedBox(height: 30),
          PlaylistGridSkeleton(itemCount: 10),
        ],
      );
    }

    if (_hasError) {
      return ContentStateView(
        icon: Icons.wifi_off_rounded,
        title: S.coreServiceUnavailable,
        subtitle: S.coreServiceHint,
        actionLabel: S.reload,
        onAction: _loadData,
      );
    }

    final sections = <Widget>[
        // 1. Editorial Greeting Header
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _greetingText(),
              style: TextStyle(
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
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 13,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),

        const SizedBox(height: 24),

        // 2. Editorial Bento Spotlight Row
        _buildBentoSpotlight(theme),

        const SizedBox(height: 30),

        // 3. Featured Banners
        if (_banners.isNotEmpty) ...[
          _buildBanners(theme),
          const SizedBox(height: 32),
        ],

        // 4. Recommended Playlists Section
        _buildSectionTitle(
          S.recommendedPlaylists,
          subtitle: S.recommendedPlaylistsHint,
          onMore: () =>
              context.read<PlayerProvider>().navigateTo('playlistSquare'),
        ),
        const SizedBox(height: 16),
        _buildPlaylistsGrid(),

        const SizedBox(height: 36),

        // 5. Latest Music Section (2-column Apple Music layout)
        _buildSectionTitle(
          S.newSongs,
          subtitle: S.newSongsHint,
        ),
        const SizedBox(height: 14),
        _buildNewSongsGrid(),

        // 6. Top Artists
        if (_topArtists.isNotEmpty) ...[
          const SizedBox(height: 36),
          _buildSectionTitle(
            S.tabTopArtists,
            onMore: () =>
                context.read<PlayerProvider>().navigateTo('browse'),
          ),
          const SizedBox(height: 16),
          _buildArtistsRow(),
        ],

        // 7. New Albums
        if (_newAlbums.isNotEmpty) ...[
          const SizedBox(height: 36),
          _buildSectionTitle(
            S.tabNewAlbums,
            onMore: () =>
                context.read<PlayerProvider>().navigateTo('browse'),
          ),
          const SizedBox(height: 16),
          _buildAlbumsRow(),
        ],

        // 8. Charts
        if (_toplists.isNotEmpty) ...[
          const SizedBox(height: 36),
          _buildSectionTitle(
            S.tabCharts,
            subtitle: S.officialCharts,
            onMore: () =>
                context.read<PlayerProvider>().navigateTo('browse'),
          ),
          const SizedBox(height: 16),
          _buildToplistsRow(),
        ],
    ];
    return ListView.builder(
      clipBehavior: Clip.none,
      padding: const EdgeInsets.fromLTRB(32, 2, 32, 120),
      cacheExtent: 0,
      itemCount: sections.length,
      itemBuilder: (_, i) => RepaintBoundary(child: sections[i]),
    );
  }

  Widget _horizontalRow({
    required double height,
    required int itemCount,
    required Widget Function(int index) itemBuilder,
  }) {
    return LayoutBuilder(builder: (context, constraints) {
      return SizedBox(
        height: height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: -264,
              top: 0,
              bottom: 0,
              width: MediaQuery.sizeOf(context).width + 24,
              child: ListView.separated(
            clipBehavior: Clip.none,
            padding: const EdgeInsets.only(left: 264),
            scrollDirection: Axis.horizontal,
            separatorBuilder: (_, _) => const SizedBox(width: 18),
            itemCount: itemCount,
            itemBuilder: (ctx, index) => itemBuilder(index),
              ),
            ),
          ],
        ),
      );
    });
  }

  Widget _buildArtistsRow() {
    final player = context.read<PlayerProvider>();
    return _horizontalRow(
      height: 168,
      itemCount: _topArtists.length,
      itemBuilder: (index) {
        final artist = _topArtists[index];
        return SizedBox(
          width: 128,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () => player.navigateTo(
                'artistDetail',
                id: artist.id,
                title: artist.name,
                meta: artist,
              ),
              child: Column(
                children: [
                  ClipOval(
                    child: CoverImage(
                      url: artist.picUrl,
                      size: 128,
                      borderRadius: 64,
                      placeholderIcon: Icons.person_rounded,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    artist.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildAlbumsRow() {
    final player = context.read<PlayerProvider>();
    return _horizontalRow(
      height: 252,
      itemCount: _newAlbums.length,
      itemBuilder: (index) {
        final album = _newAlbums[index];
        return SizedBox(
          width: 184,
          child: HoverPlayCard(
            title: album.name,
            subtitle: album.artist?.name,
            imageUrl: album.picUrl,
            onTap: () => player.navigateTo(
              'albumDetail',
              id: album.id,
              title: album.name,
              meta: album,
            ),
            onPlay: () async {
              try {
                final (_, songs) = await _core.getAlbum(album.id);
                if (songs.isNotEmpty) {
                  player.playSong(songs[0], newQueue: songs, index: 0);
                }
              } catch (_) {}
            },
          ),
        );
      },
    );
  }

  Widget _buildToplistsRow() {
    final player = context.read<PlayerProvider>();
    return _horizontalRow(
      height: 252,
      itemCount: _toplists.length,
      itemBuilder: (index) {
        final playlist = _toplists[index];
        return SizedBox(
          width: 184,
          child: HoverPlayCard(
            title: playlist.name,
            imageUrl: playlist.coverImgUrl,
            playCount: playlist.playCount,
            playCountBelow: true,
            onTap: () => player.navigateTo(
              'playlistDetail',
              id: playlist.id,
              title: playlist.name,
              meta: playlist,
            ),
            onPlay: () async {
              try {
                final (_, songs) =
                    await _core.getPlaylistDetail(playlist.id);
                if (songs.isNotEmpty) {
                  player.playSong(songs[0], newQueue: songs, index: 0);
                }
              } catch (_) {}
            },
          ),
        );
      },
    );
  }

  Widget _buildBentoSpotlight(ThemeProvider theme) {
    final player = context.read<PlayerProvider>();
    final now = DateTime.now();
    const months = [
      'JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN',
      'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'
    ];
    final monthStr = months[(now.month - 1).clamp(0, 11)];
    final dailyCover = _playlists.isNotEmpty ? _playlists.first.coverImgUrl : '';
    final previewCovers = _newSongs
        .map((s) => s.album.picUrl)
        .where((u) => u.isNotEmpty)
        .take(3)
        .toList();

    return SizedBox(
      height: 164,
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: _BentoCard(
              onTap: () => player.navigateTo('daily'),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  theme.primaryColor.withValues(alpha: 0.30),
                  theme.currentTheme.ambientDeep.withValues(alpha: 0.80),
                  const Color(0xFF161616),
                ],
                stops: const [0.0, 0.55, 1.0],
              ),
              backgroundImageUrl: dailyCover,
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Row(
                  children: [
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
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'DAILY MIX',
                            style: TextStyle(
                              color: theme.highlightColor.withValues(alpha: 0.85),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.4,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            S.dailyRecommend,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            S.dailyTasteHint,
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
                        color: Color(0xFF0A0B0F),
                        size: 26,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 18),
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
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF1F2230),
                  Color(0xFF13141C),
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
                          Text(
                            'FRESH PICKS',
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.4,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            S.newSongs,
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
                                ? S.playNewSongsCount(_newSongs.length)
                                : S.exploreChartsAndNew,
                            style: TextStyle(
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
                                for (int i = previewCovers.length - 1;
                                    i >= 0;
                                    i--)
                                  Positioned(
                                    right: i * 18.0,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(12),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black
                                                .withValues(alpha: 0.45),
                                            blurRadius: 12,
                                            offset: const Offset(0, 4),
                                          ),
                                        ],
                                      ),
                                      child: CoverImage(
                                        url: previewCovers[i],
                                        size: 72 - (i * 5.0),
                                        borderRadius: 11,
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

    // Bleed left under the sidebar: viewport starts at the window edge,
    // first card still aligned via left padding; scrolling slides cards
    // under the frosted glass.
    return LayoutBuilder(builder: (context, constraints) {
      return SizedBox(
        height: 198,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: -264,
              top: 0,
              bottom: 0,
              width: MediaQuery.sizeOf(context).width + 24,
              child: ListView.separated(
            clipBehavior: Clip.none,
            padding: const EdgeInsets.only(left: 264),
            scrollDirection: Axis.horizontal,
        separatorBuilder: (_, _) => const SizedBox(width: 16),
        itemCount: _banners.length,
        itemBuilder: (ctx, index) {
          final banner = _banners[index];
          return SizedBox(
            width: 400,
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                banner.typeTitle,
                style: TextStyle(
                  color: theme.primaryColor,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: _BannerCard(
            banner: banner,
            accent: theme.primaryColor,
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
                player.navigateTo(
                  'albumDetail',
                  id: banner.targetId!,
                  title: banner.typeTitle,
                );
              } else if (banner.targetType == 1000) {
                player.navigateTo(
                  'playlistDetail',
                  id: banner.targetId!,
                  title: banner.typeTitle,
                );
              }
            },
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
    });
  }

  Widget _buildSectionTitle(
    String title, {
    String? subtitle,
    VoidCallback? onMore,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          title,
          style: TextStyle(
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
            style: TextStyle(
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
                    S.viewMore,
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textMuted,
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

    // Horizontal row like the native home: square covers stay square and
    // complete, cards scroll sideways instead of a uniform square grid.
    return LayoutBuilder(builder: (context, constraints) {
      return SizedBox(
        height: 252,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: -264,
              top: 0,
              bottom: 0,
              width: MediaQuery.sizeOf(context).width + 24,
              child: ListView.separated(
            clipBehavior: Clip.none,
            padding: const EdgeInsets.only(left: 264),
            scrollDirection: Axis.horizontal,
        separatorBuilder: (_, _) => const SizedBox(width: 18),
        itemCount: _playlists.length,
        itemBuilder: (ctx, index) {
          final playlist = _playlists[index];
          return SizedBox(
            width: 184,
            child: HoverPlayCard(
              title: playlist.name,
              imageUrl: playlist.coverImgUrl,
              playCount: playlist.playCount,
              playCountBelow: true,
              onTap: () => player.navigateTo(
                'playlistDetail',
                id: playlist.id,
                title: playlist.name,
                meta: playlist,
              ),
              onPlay: () async {
                try {
                  final (_, songs) = await _core.getPlaylistDetail(playlist.id);
                  if (songs.isNotEmpty) {
                    player.playSong(songs[0], newQueue: songs, index: 0);
                  }
                } catch (_) {}
              },
            ),
          );
            },
              ),
            ),
          ],
        ),
      );
    });
  }

  Widget _buildNewSongsGrid() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = (constraints.maxWidth / 340).floor().clamp(2, 3);

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 14,
            mainAxisSpacing: 8,
            mainAxisExtent: 64,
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

class _BannerCard extends StatefulWidget {
  final BannerItem banner;
  final Color accent;
  final VoidCallback onTap;

  const _BannerCard({
    required this.banner,
    required this.accent,
    required this.onTap,
  });

  @override
  State<_BannerCard> createState() => _BannerCardState();
}

class _BannerCardState extends State<_BannerCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _hover ? 1.018 : 1.0,
          duration: const Duration(milliseconds: 160),
          child: Container(
            width: 400,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: Colors.white.withValues(alpha: _hover ? 0.18 : 0.08),
                width: 0.8,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: _hover ? 0.42 : 0.28),
                  blurRadius: _hover ? 22 : 14,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CoverImage(
                    url: widget.banner.imageUrl,
                    size: 400,
                    height: 168,
                    borderRadius: 16,
                    showBorder: false,
                  ),
                  Positioned(
                    right: 12,
                    bottom: 12,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: widget.accent.withValues(alpha: 0.86),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            widget.banner.typeTitle,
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
      ),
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
    context.watch<LanguageProvider>();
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
                if (widget.backgroundImageUrl != null &&
                    widget.backgroundImageUrl!.isNotEmpty)
                  Opacity(
                    opacity: 0.22,
                    child: ImageFiltered(
                      imageFilter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                      child: CoverImage(
                        url: widget.backgroundImageUrl!,
                        size: 200,
                        borderRadius: 0,
                        showBorder: false,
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
                        color:
                            Colors.white.withValues(alpha: _hover ? 0.18 : 0.09),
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
    context.watch<LanguageProvider>();
    final isCurrent = context.select<PlayerProvider, bool>(
      (p) => p.currentSong?.id == widget.song.id,
    );
    final isPlaying = context.select<PlayerProvider, bool>(
      (p) => p.currentSong?.id == widget.song.id && p.isPlaying,
    );
    final isLiked = context.select<PlayerProvider, bool>(
      (p) => p.likedSongIds.contains(widget.song.id),
    );
    final accent = context.select<ThemeProvider, Color>((t) => t.primaryColor);
    final player = context.read<PlayerProvider>();

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: () => player.playSong(
          widget.song,
          newQueue: widget.queue,
          index: widget.index,
        ),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: isCurrent
                ? accent.withValues(alpha: 0.14)
                : (_hover
                    ? Colors.white.withValues(alpha: 0.07)
                    : Colors.white.withValues(alpha: 0.03)),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isCurrent
                  ? accent.withValues(alpha: 0.32)
                  : Colors.white.withValues(alpha: _hover ? 0.09 : 0.045),
              width: 0.7,
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 24,
                child: Center(
                  child: isCurrent
                      ? EqualizerIndicator(
                          isPlaying: isPlaying,
                          color: accent,
                          size: 13,
                        )
                      : _hover
                          ? const Icon(
                              Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 16,
                            )
                          : Text(
                              '${widget.index + 1}',
                              style: TextStyle(
                                color: AppColors.textSubtle,
                                fontSize: 11.5,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                ),
              ),
              const SizedBox(width: 8),
              CoverImage(
                url: widget.song.album.picUrl,
                size: 46,
                borderRadius: 9,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.song.name,
                      style: TextStyle(
                        color: isCurrent ? accent : AppColors.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    ArtistLinks(
                      artists: widget.song.artists,
                      fallbackText: widget.song.artistText,
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              if (_hover || isLiked)
                IconButton(
                  icon: Icon(
                    isLiked
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    size: 15,
                    color: isLiked ? accent : AppColors.textMuted,
                  ),
                  onPressed: () => player.toggleLike(widget.song),
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 26, minHeight: 26),
                ),
              const SizedBox(width: 4),
              Text(
                widget.song.durationText,
                style: TextStyle(
                  color: AppColors.textSubtle,
                  fontSize: 11.5,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
