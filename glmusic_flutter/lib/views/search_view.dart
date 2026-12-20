import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../components/hover_play_card.dart';
import '../components/shared_ui.dart';
import '../components/song_row.dart';
import '../models/app_theme.dart';
import '../models/music.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';
import '../services/rust_core_service.dart';
import '../l10n/app_strings.dart';
import '../providers/language_provider.dart';

class SearchView extends StatefulWidget {
  final String? initialQuery;

  const SearchView({super.key, this.initialQuery});

  @override
  State<SearchView> createState() => _SearchViewState();
}

class _SearchViewState extends State<SearchView> {
  final RustCoreService _core = RustCoreService();
  final TextEditingController _searchController = TextEditingController();

  List<String> _hotKeywords = [];
  List<String> _recentKeywords = [];
  List<Song> _songResults = [];
  List<Playlist> _playlistResults = [];
  List<Album> _albumResults = [];
  List<Artist> _artistResults = [];
  bool _isSearching = false;
  bool _hasSearched = false;
  int _selectedTab = 0;

  @override
  void initState() {
    super.initState();
    _loadHotKeywords();
    _loadRecentKeywords();
    if (widget.initialQuery != null && widget.initialQuery!.trim().isNotEmpty) {
      _searchController.text = widget.initialQuery!.trim();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _performSearch(widget.initialQuery!.trim());
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadRecentKeywords() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('glmusic_recent_searches') ?? [];
      if (mounted) setState(() => _recentKeywords = list);
    } catch (_) {}
  }

  Future<void> _saveRecentKeyword(String keyword) async {
    final list = List<String>.from(_recentKeywords);
    list.remove(keyword);
    list.insert(0, keyword);
    if (list.length > 15) {
      list.removeRange(15, list.length);
    }
    setState(() => _recentKeywords = list);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('glmusic_recent_searches', list);
    } catch (_) {}
  }

  Future<void> _clearRecentKeywords() async {
    setState(() => _recentKeywords = []);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('glmusic_recent_searches');
    } catch (_) {}
  }

  Future<void> _loadHotKeywords() async {
    final list = await _core.getHotSearch();
    if (mounted) setState(() => _hotKeywords = list);
  }

  Future<void> _performSearch(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;

    _saveRecentKeyword(trimmed);

    setState(() {
      _isSearching = true;
      _hasSearched = true;
    });

    try {
      final results = await Future.wait([
        _core.search(trimmed, type: 1, limit: 30),
        _core.search(trimmed, type: 1000, limit: 20),
        _core.search(trimmed, type: 10, limit: 20),
        _core.search(trimmed, type: 100, limit: 20),
      ]);

      final rawSongs = (results[0]['songs'] ?? []) as List<dynamic>;
      final songs = rawSongs
          .map((s) => Song.fromRaw(s as Map<String, dynamic>))
          .toList();

      final rawPlaylists = (results[1]['playlists'] ?? []) as List<dynamic>;
      final playlists = rawPlaylists
          .map((p) => Playlist.fromJson(p as Map<String, dynamic>))
          .toList();

      final rawAlbums = (results[2]['albums'] ?? []) as List<dynamic>;
      final albums = rawAlbums
          .map((a) => Album.fromJson(a as Map<String, dynamic>))
          .toList();

      final rawArtists = (results[3]['artists'] ?? []) as List<dynamic>;
      final artists = rawArtists
          .map((a) => Artist.fromJson(a as Map<String, dynamic>))
          .toList();

      if (mounted) {
        setState(() {
          _songResults = songs;
          _playlistResults = playlists;
          _albumResults = albums;
          _artistResults = artists;
          _isSearching = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final accent = context.select<ThemeProvider, Color>((t) => t.primaryColor);
    final player = context.read<PlayerProvider>();

    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 2, 32, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.borderLight, width: 0.8),
            ),
            child: Row(
              children: [
                const SizedBox(width: 16),
                Icon(Icons.search_rounded, color: accent, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    autofocus: widget.initialQuery == null,
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 14.5,
                    ),
                    cursorColor: accent,
                    decoration: InputDecoration(
                      hintText: S.searchHint,
                      hintStyle:
                          TextStyle(color: AppColors.textSubtle, fontSize: 14),
                      border: InputBorder.none,
                      isDense: true,
                    ),
                    onChanged: (_) => setState(() {}),
                    onSubmitted: _performSearch,
                  ),
                ),
                if (_searchController.text.isNotEmpty)
                  IconButton(
                    icon: Icon(
                      Icons.close_rounded,
                      color: AppColors.textMuted,
                      size: 18,
                    ),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _hasSearched = false);
                    },
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 36, minHeight: 36),
                  ),
                const SizedBox(width: 6),
              ],
            ),
          ),
          const SizedBox(height: 22),
          if (!_hasSearched)
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 120),
                children: [
                  if (_recentKeywords.isNotEmpty) ...[
                    Row(
                      children: [
                        Text(
                          S.recentSearches,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: _clearRecentKeywords,
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.textMuted,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                          ),
                          child: Text(S.clear, style: TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: _recentKeywords.map((kw) {
                        return _SearchChip(
                          label: kw,
                          icon: Icons.history_rounded,
                          onTap: () {
                            _searchController.text = kw;
                            _performSearch(kw);
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 28),
                  ],
                  if (_hotKeywords.isNotEmpty) ...[
                    Text(
                      S.trendingSearches,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: _hotKeywords.asMap().entries.map((entry) {
                        final isTop = entry.key < 3;
                        return _SearchChip(
                          label: entry.value,
                          highlightColor: isTop ? accent : null,
                          onTap: () {
                            _searchController.text = entry.value;
                            _performSearch(entry.value);
                          },
                        );
                      }).toList(),
                    ),
                  ],
                ],
              ),
            ),
          if (_hasSearched) ...[
            Row(
              children: [
                _buildTabButton(S.tabSongs, _songResults.length, 0, accent),
                const SizedBox(width: 8),
                _buildTabButton(S.tabPlaylists, _playlistResults.length, 1, accent),
                const SizedBox(width: 8),
                _buildTabButton(S.tabAlbums, _albumResults.length, 2, accent),
                const SizedBox(width: 8),
                _buildTabButton(S.tabArtists, _artistResults.length, 3, accent),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: _isSearching
                  ? const SongListSkeleton(itemCount: 8)
                  : _buildSelectedTabContent(player),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTabButton(String label, int count, int index, Color accent) {
    final isSelected = _selectedTab == index;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => setState(() => _selectedTab = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 7),
          decoration: BoxDecoration(
            color:
                isSelected ? accent : Colors.white.withValues(alpha: 0.055),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: isSelected ? Colors.white : AppColors.textSecondary,
                  fontSize: 12.5,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                '$count',
                style: TextStyle(
                  color: isSelected ? Colors.white70 : AppColors.textSubtle,
                  fontSize: 11,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSelectedTabContent(PlayerProvider player) {
    switch (_selectedTab) {
      case 0:
        return _buildSongResults();
      case 1:
        return _buildPlaylistResults(player);
      case 2:
        return _buildAlbumResults(player);
      case 3:
        return _buildArtistResults(player);
      default:
        return _buildSongResults();
    }
  }

  Widget _buildSongResults() {
    if (_songResults.isEmpty) {
      return ContentStateView(
        icon: Icons.music_off_rounded,
        title: S.noMatchingSongs,
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 120),
      itemCount: _songResults.length,
      itemBuilder: (ctx, index) => SongRow(
        index: index,
        song: _songResults[index],
        queue: _songResults,
        showAlbum: true,
        showCover: true,
      ),
    );
  }

  Widget _buildPlaylistResults(PlayerProvider player) {
    if (_playlistResults.isEmpty) {
      return ContentStateView(
        icon: Icons.queue_music_rounded,
        title: S.noMatchingPlaylists,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = (constraints.maxWidth / 172).floor().clamp(4, 6);

        return GridView.builder(
          padding: const EdgeInsets.only(bottom: 120),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 20,
            mainAxisSpacing: 24,
            childAspectRatio: 0.76,
          ),
          itemCount: _playlistResults.length,
          itemBuilder: (ctx, index) {
            final pl = _playlistResults[index];
            return HoverPlayCard(
              title: pl.name,
              imageUrl: pl.coverImgUrl,
              playCount: pl.playCount,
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
    );
  }

  Widget _buildAlbumResults(PlayerProvider player) {
    if (_albumResults.isEmpty) {
      return ContentStateView(
        icon: Icons.album_outlined,
        title: S.noMatchingAlbums,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = (constraints.maxWidth / 172).floor().clamp(4, 6);

        return GridView.builder(
          padding: const EdgeInsets.only(bottom: 120),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 20,
            mainAxisSpacing: 24,
            childAspectRatio: 0.76,
          ),
          itemCount: _albumResults.length,
          itemBuilder: (ctx, index) {
            final album = _albumResults[index];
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

  Widget _buildArtistResults(PlayerProvider player) {
    if (_artistResults.isEmpty) {
      return ContentStateView(
        icon: Icons.person_off_rounded,
        title: S.noMatchingArtists,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = (constraints.maxWidth / 160).floor().clamp(4, 6);

        return GridView.builder(
          padding: const EdgeInsets.only(bottom: 120),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 20,
            mainAxisSpacing: 22,
            childAspectRatio: 0.82,
          ),
          itemCount: _artistResults.length,
          itemBuilder: (ctx, index) {
            final artist = _artistResults[index];
            return InkWell(
              onTap: () => player.navigateTo(
                'artistDetail',
                id: artist.id,
                title: artist.name,
                meta: artist,
              ),
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  children: [
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.35),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: ClipOval(
                          child: CoverImage(
                            url: artist.picUrl,
                            size: 160,
                            borderRadius: 80,
                            placeholderIcon: Icons.person_rounded,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      artist.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _SearchChip extends StatefulWidget {
  final String label;
  final IconData? icon;
  final Color? highlightColor;
  final VoidCallback onTap;

  const _SearchChip({
    required this.label,
    this.icon,
    this.highlightColor,
    required this.onTap,
  });

  @override
  State<_SearchChip> createState() => _SearchChipState();
}

class _SearchChipState extends State<_SearchChip> {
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
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: _hover
                ? Colors.white.withValues(alpha: 0.11)
                : Colors.white.withValues(alpha: 0.055),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: Colors.white.withValues(alpha: _hover ? 0.14 : 0.07),
              width: 0.7,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[
                Icon(widget.icon, size: 13.5, color: AppColors.textMuted),
                const SizedBox(width: 6),
              ] else if (widget.highlightColor != null) ...[
                Icon(
                  Icons.local_fire_department_rounded,
                  size: 14,
                  color: widget.highlightColor,
                ),
                const SizedBox(width: 5),
              ],
              Text(
                widget.label,
                style: TextStyle(
                  color: _hover ? Colors.white : AppColors.textSecondary,
                  fontSize: 12.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
