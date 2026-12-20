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

/// 3-tab discovery hub: 排行榜 · 新碟上架 · 热门歌手
class BrowseView extends StatefulWidget {
  const BrowseView({super.key});

  @override
  State<BrowseView> createState() => _BrowseViewState();
}

class _BrowseViewState extends State<BrowseView> {
  final RustCoreService _core = RustCoreService();

  int _selectedTab = 0; // 0: 排行榜, 1: 新碟上架, 2: 热门歌手
  List<Playlist> _toplists = [];
  List<Album> _newAlbums = [];
  List<Artist> _topArtists = [];
  bool _isLoading = true;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _hydrateAndLoad();
  }

  void _hydrateAndLoad() {
    final cachedTop = _core.cache.getSync<List<Playlist>>('toplists');
    final cachedAlbums = _core.cache.getSync<List<Album>>('new_albums_30');
    final cachedArtists = _core.cache.getSync<List<Artist>>('top_artists_30');

    if (cachedTop != null && cachedAlbums != null && cachedArtists != null) {
      _toplists = cachedTop;
      _newAlbums = cachedAlbums;
      _topArtists = cachedArtists;
      _isLoading = false;
      return;
    }
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() {
      _isLoading = true;
      _hasError = false;
    });
    try {
      final results = await Future.wait([
        _core.getToplists(),
        _core.getNewAlbums(limit: 30),
        _core.getTopArtists(limit: 30),
      ]);
      if (mounted) {
        setState(() {
          _toplists = results[0] as List<Playlist>;
          _newAlbums = results[1] as List<Album>;
          _topArtists = results[2] as List<Artist>;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _hasError =
              _toplists.isEmpty && _newAlbums.isEmpty && _topArtists.isEmpty;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final player = context.read<PlayerProvider>();
    final accent = context.select<ThemeProvider, Color>((t) => t.primaryColor);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 2, 32, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    S.browseCharts,
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    S.browseSubtitle,
                    style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                  ),
                ],
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.055),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.borderSubtle, width: 0.7),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _DiscoveryTab(
                      label: S.tabCharts,
                      selected: _selectedTab == 0,
                      accent: accent,
                      onTap: () => setState(() => _selectedTab = 0),
                    ),
                    _DiscoveryTab(
                      label: S.tabNewAlbums,
                      selected: _selectedTab == 1,
                      accent: accent,
                      onTap: () => setState(() => _selectedTab = 1),
                    ),
                    _DiscoveryTab(
                      label: S.tabTopArtists,
                      selected: _selectedTab == 2,
                      accent: accent,
                      onTap: () => setState(() => _selectedTab = 2),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _isLoading
              ? const Padding(
                  padding: EdgeInsets.fromLTRB(32, 12, 32, 0),
                  child: PlaylistGridSkeleton(itemCount: 10),
                )
              : _hasError
                  ? ContentStateView(
                      icon: Icons.cloud_off_rounded,
                      title: S.browseLoadFailed,
                      actionLabel: S.retry,
                      onAction: _loadAll,
                    )
                  : _buildTabBody(player),
        ),
      ],
    );
  }

  Widget _buildTabBody(PlayerProvider player) {
    switch (_selectedTab) {
      case 0:
        return _buildToplists(player);
      case 1:
        return _buildNewAlbums(player);
      case 2:
        return _buildTopArtists(player);
      default:
        return _buildToplists(player);
    }
  }

  Widget _buildToplists(PlayerProvider player) {
    final officialCharts = _toplists.take(4).toList();
    final globalCharts = _toplists.skip(4).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 10, 32, 120),
      children: [
        Text(
          S.officialCharts,
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final crossAxisCount = constraints.maxWidth > 760 ? 4 : 2;
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: crossAxisCount,
                crossAxisSpacing: 20,
                mainAxisSpacing: 22,
                childAspectRatio: 0.78,
              ),
              itemCount: officialCharts.length,
              itemBuilder: (ctx, index) {
                final pl = officialCharts[index];
                return HoverPlayCard(
                  title: pl.name,
                  subtitle: pl.description,
                  imageUrl: pl.coverImgUrl,
                  onTap: () => player.navigateTo(
                    'playlistDetail',
                    id: pl.id,
                    title: pl.name,
                    meta: pl,
                  ),
                  onPlay: () async {
                    try {
                      final (_, songs) = await _core.getPlaylistDetail(pl.id);
                      if (songs.isNotEmpty) {
                        player.playSong(songs[0], newQueue: songs, index: 0);
                      }
                    } catch (_) {}
                  },
                );
              },
            );
          },
        ),
        const SizedBox(height: 34),
        Text(
          S.globalCharts,
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final crossAxisCount =
                (constraints.maxWidth / 172).floor().clamp(4, 6);
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: crossAxisCount,
                crossAxisSpacing: 20,
                mainAxisSpacing: 24,
                childAspectRatio: 0.76,
              ),
              itemCount: globalCharts.length,
              itemBuilder: (ctx, index) {
                final pl = globalCharts[index];
                return HoverPlayCard(
                  title: pl.name,
                  imageUrl: pl.coverImgUrl,
                  onTap: () => player.navigateTo(
                    'playlistDetail',
                    id: pl.id,
                    title: pl.name,
                    meta: pl,
                  ),
                  onPlay: () async {
                    try {
                      final (_, songs) = await _core.getPlaylistDetail(pl.id);
                      if (songs.isNotEmpty) {
                        player.playSong(songs[0], newQueue: songs, index: 0);
                      }
                    } catch (_) {}
                  },
                );
              },
            );
          },
        ),
      ],
    );
  }

  Widget _buildNewAlbums(PlayerProvider player) {
    if (_newAlbums.isEmpty) {
      return ContentStateView(
        icon: Icons.album_outlined,
        title: S.noNewAlbums,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = (constraints.maxWidth / 172).floor().clamp(4, 6);
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(32, 10, 32, 120),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 20,
            mainAxisSpacing: 24,
            childAspectRatio: 0.74,
          ),
          itemCount: _newAlbums.length,
          itemBuilder: (ctx, index) {
            final album = _newAlbums[index];
            return HoverPlayCard(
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
            );
          },
        );
      },
    );
  }

  Widget _buildTopArtists(PlayerProvider player) {
    if (_topArtists.isEmpty) {
      return ContentStateView(
        icon: Icons.people_outline_rounded,
        title: S.noTopArtists,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = (constraints.maxWidth / 160).floor().clamp(4, 6);
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(32, 10, 32, 120),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 20,
            mainAxisSpacing: 24,
            childAspectRatio: 0.82,
          ),
          itemCount: _topArtists.length,
          itemBuilder: (ctx, index) {
            final artist = _topArtists[index];
            return _ArtistGridTile(
              artist: artist,
              onTap: () => player.navigateTo(
                'artistDetail',
                id: artist.id,
                title: artist.name,
                meta: artist,
              ),
            );
          },
        );
      },
    );
  }
}

class _DiscoveryTab extends StatelessWidget {
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  const _DiscoveryTab({
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? accent : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : AppColors.textSecondary,
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}

class _ArtistGridTile extends StatefulWidget {
  final Artist artist;
  final VoidCallback onTap;

  const _ArtistGridTile({required this.artist, required this.onTap});

  @override
  State<_ArtistGridTile> createState() => _ArtistGridTileState();
}

class _ArtistGridTileState extends State<_ArtistGridTile> {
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
          duration: const Duration(milliseconds: 180),
          transform: Matrix4.translationValues(0, _hover ? -4.0 : 0.0, 0),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: _hover
                ? Colors.white.withValues(alpha: 0.05)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black
                            .withValues(alpha: _hover ? 0.45 : 0.28),
                        blurRadius: _hover ? 20 : 12,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: CoverImage(
                      url: widget.artist.picUrl,
                      size: 160,
                      borderRadius: 80,
                      placeholderIcon: Icons.person_rounded,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                widget.artist.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: _hover ? Colors.white : AppColors.textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
