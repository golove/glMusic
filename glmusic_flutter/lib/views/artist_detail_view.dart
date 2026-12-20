import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../components/hover_play_card.dart';
import '../components/shared_ui.dart';
import '../components/song_row.dart';
import '../models/app_theme.dart';
import '../models/music.dart';
import '../providers/download_provider.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';
import '../services/rust_core_service.dart';
import '../l10n/app_strings.dart';
import '../providers/language_provider.dart';

class ArtistDetailView extends StatefulWidget {
  final int artistId;
  final Artist? initialArtist;

  const ArtistDetailView({
    super.key,
    required this.artistId,
    this.initialArtist,
  });

  @override
  State<ArtistDetailView> createState() => _ArtistDetailViewState();
}

class _ArtistDetailViewState extends State<ArtistDetailView> {
  final RustCoreService _core = RustCoreService();

  Map<String, dynamic>? _artistData;
  List<Song> _hotSongs = [];
  List<Album> _albums = [];
  bool _isLoading = true;
  bool _hasError = false;
  int _selectedTab = 0;

  @override
  void initState() {
    super.initState();
    _loadArtist();
  }

  Future<void> _loadArtist() async {
    final cachedDetail = _core.cache.getSync<Map<String, dynamic>>(
      'artist_detail_${widget.artistId}',
    );
    final cachedAlbums = _core.cache.getSync<List<Album>>(
      'artist_albums_${widget.artistId}_30',
    );

    if (cachedDetail != null && cachedAlbums != null) {
      final rawSongs = (cachedDetail['hotSongs'] ?? []) as List<dynamic>;
      setState(() {
        _artistData = cachedDetail['artist'] as Map<String, dynamic>? ?? {};
        _hotSongs = rawSongs
            .map((s) => Song.fromRaw(s as Map<String, dynamic>))
            .toList();
        _albums = cachedAlbums;
        _isLoading = false;
        _hasError = false;
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _hasError = false;
    });
    try {
      final results = await Future.wait([
        _core.getArtistDetail(widget.artistId),
        _core.getArtistAlbums(widget.artistId, limit: 30),
      ]);

      final detail = results[0] as Map<String, dynamic>;
      final albums = results[1] as List<Album>;

      final rawSongs = (detail['hotSongs'] ?? []) as List<dynamic>;
      final hotSongs = rawSongs
          .map((s) => Song.fromRaw(s as Map<String, dynamic>))
          .toList();

      if (mounted) {
        setState(() {
          _artistData = detail['artist'] as Map<String, dynamic>? ?? {};
          _hotSongs = hotSongs;
          _albums = albums;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _hasError = _hotSongs.isEmpty && _albums.isEmpty;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final accent = context.select<ThemeProvider, Color>((t) => t.primaryColor);
    final player = context.read<PlayerProvider>();

    if (_isLoading && _hotSongs.isEmpty) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(32, 2, 32, 0),
        child: Column(
          children: [
            ShimmerBox(height: 200, borderRadius: 22),
            SizedBox(height: 24),
            SongListSkeleton(itemCount: 8),
          ],
        ),
      );
    }

    if (_hasError && _hotSongs.isEmpty) {
      return ContentStateView(
        icon: Icons.person_off_rounded,
        title: S.artistLoadFailed,
        actionLabel: S.retry,
        onAction: _loadArtist,
      );
    }

    final artistName =
        _artistData?['name'] as String? ??
        widget.initialArtist?.name ??
        S.artistDetail;
    final avatarUrl =
        (_artistData?['picUrl'] ??
                _artistData?['img1v1Url'] ??
                widget.initialArtist?.picUrl ??
                '')
            as String;
    final briefDesc = _artistData?['briefDesc'] as String? ?? '';
    final musicSize = _artistData?['musicSize'] as num? ?? _hotSongs.length;
    final albumSize = _artistData?['albumSize'] as num? ?? _albums.length;

    // Fixed header: hero card + tabs stay put, only the song
    // list / album grid below scrolls (matches the native pages).
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 2, 32, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DetailHeader(
                coverUrl: avatarUrl,
                placeholderIcon: Icons.person_rounded,
                circularCover: true,
                eyebrow: 'ARTIST',
                title: artistName,
                description: briefDesc.isEmpty ? null : briefDesc,
                accent: accent,
                meta: Text(
                  S.artistStats(musicSize.toInt(), albumSize.toInt()),
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
                playLabel: S.playTopSongs,
                onPlay: _hotSongs.isEmpty
                    ? null
                    : () => player.playSong(
                        _hotSongs[0],
                        newQueue: _hotSongs,
                        index: 0,
                      ),
                onShuffle: _hotSongs.isEmpty
                    ? null
                    : () {
                        final shuffled = List<Song>.from(_hotSongs)
                          ..shuffle();
                        player.playSong(
                          shuffled[0],
                          newQueue: shuffled,
                          index: 0,
                        );
                      },
                onDownloadAll: _hotSongs.isEmpty
                    ? null
                    : () => downloadAllWithFeedback(
                        context,
                        _hotSongs,
                        () => context
                            .read<DownloadProvider>()
                            .downloadAll(_hotSongs),
                      ),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  _buildTab(S.hotSongs, _hotSongs.length, 0, accent),
                  const SizedBox(width: 10),
                  _buildTab(S.allAlbums, _albums.length, 1, accent),
                ],
              ),
              const SizedBox(height: 16),
              if (_selectedTab == 0)
                SongListHeader(showCover: true, showAlbum: true),
            ],
          ),
        ),
        Expanded(
          child: _selectedTab == 0
              ? ListView.builder(
                  padding: const EdgeInsets.fromLTRB(32, 0, 32, 120),
                  itemCount: _hotSongs.length,
                  itemBuilder: (ctx, index) => SongRow(
                    index: index,
                    song: _hotSongs[index],
                    queue: _hotSongs,
                    showAlbum: true,
                    showCover: true,
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final crossAxisCount = ((constraints.maxWidth - 64) / 172)
                        .floor()
                        .clamp(4, 6);
                    return GridView.builder(
                      padding: const EdgeInsets.fromLTRB(32, 0, 32, 120),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: crossAxisCount,
                        crossAxisSpacing: 20,
                        mainAxisSpacing: 24,
                        childAspectRatio: 0.76,
                      ),
                      itemCount: _albums.length,
                      itemBuilder: (ctx, index) {
                        final album = _albums[index];
                        return HoverPlayCard(
                          title: album.name,
                          subtitle: album.publishTime != null
                              ? '${DateTime.fromMillisecondsSinceEpoch(album.publishTime!).year}'
                              : null,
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
                                player.playSong(
                                  songs[0],
                                  newQueue: songs,
                                  index: 0,
                                );
                              }
                            } catch (_) {}
                          },
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildTab(String label, int count, int index, Color accent) {
    final isSelected = _selectedTab == index;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => setState(() => _selectedTab = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
          decoration: BoxDecoration(
            color: isSelected ? accent : Colors.white.withValues(alpha: 0.055),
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
}
