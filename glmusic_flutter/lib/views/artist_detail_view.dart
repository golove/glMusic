import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/app_theme.dart';
import '../models/music.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';
import '../services/rust_core_service.dart';
import '../components/song_row.dart';
import '../components/hover_play_card.dart';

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
  int _selectedTab = 0;

  @override
  void initState() {
    super.initState();
    _loadArtist();
  }

  Future<void> _loadArtist() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        _core.getArtistDetail(widget.artistId),
        _core.getArtistAlbums(widget.artistId, limit: 30),
      ]);

      final detail = results[0] as Map<String, dynamic>;
      final albums = results[1] as List<Album>;

      final rawSongs = (detail['hotSongs'] ?? []) as List<dynamic>;
      final hotSongs = rawSongs.map((s) => Song.fromRaw(s as Map<String, dynamic>)).toList();

      if (mounted) {
        setState(() {
          _artistData = detail['artist'] as Map<String, dynamic>? ?? {};
          _hotSongs = hotSongs;
          _albums = albums;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    final player = context.watch<PlayerProvider>();

    if (_isLoading && _hotSongs.isEmpty) {
      return Center(
        child: CircularProgressIndicator(
          strokeWidth: 2.2,
          valueColor: AlwaysStoppedAnimation<Color>(theme.primaryColor),
        ),
      );
    }

    final artistName = _artistData?['name'] as String? ?? widget.initialArtist?.name ?? '艺人详情';
    final avatarUrl = (_artistData?['picUrl'] ?? _artistData?['img1v1Url'] ?? widget.initialArtist?.picUrl ?? '') as String;
    final briefDesc = _artistData?['briefDesc'] as String? ?? '';
    final musicSize = _artistData?['musicSize'] as num? ?? _hotSongs.length;
    final albumSize = _artistData?['albumSize'] as num? ?? _albums.length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 20, 32, 120),
      children: [
        // Artist Hero Banner
        ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Stack(
            children: [
              if (avatarUrl.isNotEmpty)
                Positioned.fill(
                  child: Opacity(
                    opacity: 0.25,
                    child: ImageFiltered(
                      imageFilter: ImageFilter.blur(sigmaX: 48, sigmaY: 48),
                      child: CachedNetworkImage(imageUrl: avatarUrl, fit: BoxFit.cover),
                    ),
                  ),
                ),
              Container(
                padding: const EdgeInsets.all(26),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Colors.white.withValues(alpha: 0.06),
                      Colors.black.withValues(alpha: 0.35),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: AppColors.borderSubtle, width: 0.8),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.45),
                            blurRadius: 24,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: avatarUrl.isNotEmpty
                            ? CachedNetworkImage(
                                imageUrl: avatarUrl,
                                width: 148,
                                height: 148,
                                fit: BoxFit.cover,
                                errorWidget: (_, _, _) => Container(
                                  width: 148,
                                  height: 148,
                                  color: AppColors.surfaceElevated,
                                  child: const Icon(Icons.person, size: 60, color: Colors.white24),
                                ),
                              )
                            : Container(
                                width: 148,
                                height: 148,
                                color: AppColors.surfaceElevated,
                                child: const Icon(Icons.person, size: 60, color: Colors.white24),
                              ),
                      ),
                    ),

                    const SizedBox(width: 28),

                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'ARTIST',
                            style: TextStyle(
                              color: theme.primaryColor,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.4,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            artistName,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 28,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '单曲 $musicSize 首  ·  专辑 $albumSize 张',
                            style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
                          ),
                          if (briefDesc.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              briefDesc,
                              style: const TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 12.5,
                                height: 1.45,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                          const SizedBox(height: 18),
                          ElevatedButton.icon(
                            icon: const Icon(Icons.play_arrow_rounded, size: 20),
                            label: const Text(
                              '播放热门单曲',
                              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: theme.primaryColor,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(22),
                              ),
                              elevation: 0,
                            ),
                            onPressed: _hotSongs.isEmpty
                                ? null
                                : () => player.playSong(_hotSongs[0], newQueue: _hotSongs, index: 0),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 24),

        // Tabs
        Row(
          children: [
            _buildTab('热门歌曲', _hotSongs.length, 0, theme),
            const SizedBox(width: 10),
            _buildTab('所有专辑', _albums.length, 1, theme),
          ],
        ),

        const SizedBox(height: 16),

        if (_selectedTab == 0) ...[
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                SizedBox(width: 34, child: Text('#', style: TextStyle(color: AppColors.textSubtle, fontSize: 11.5))),
                SizedBox(width: 58),
                Expanded(flex: 5, child: Text('歌曲', style: TextStyle(color: AppColors.textSubtle, fontSize: 11.5))),
                Expanded(flex: 3, child: Text('歌手', style: TextStyle(color: AppColors.textSubtle, fontSize: 11.5))),
                Expanded(flex: 4, child: Text('专辑', style: TextStyle(color: AppColors.textSubtle, fontSize: 11.5))),
                SizedBox(
                  width: 96,
                  child: Text('时长', style: TextStyle(color: AppColors.textSubtle, fontSize: 11.5), textAlign: TextAlign.right),
                ),
              ],
            ),
          ),
          const Divider(color: AppColors.borderSubtle, height: 1),
          const SizedBox(height: 6),

          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _hotSongs.length,
            itemBuilder: (ctx, index) {
              return SongRow(
                index: index,
                song: _hotSongs[index],
                queue: _hotSongs,
                showAlbum: true,
                showCover: true,
              );
            },
          ),
        ] else ...[
          LayoutBuilder(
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
                itemCount: _albums.length,
                itemBuilder: (ctx, index) {
                  final album = _albums[index];
                  return HoverPlayCard(
                    title: album.name,
                    subtitle: album.publishTime != null
                        ? '${DateTime.fromMillisecondsSinceEpoch(album.publishTime!).year}'
                        : null,
                    imageUrl: album.picUrl,
                    onTap: () => player.navigateTo('albumDetail', id: album.id, meta: album),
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
          ),
        ],
      ],
    );
  }

  Widget _buildTab(String label, int count, int index, ThemeProvider theme) {
    final isSelected = _selectedTab == index;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => setState(() => _selectedTab = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
          decoration: BoxDecoration(
            color: isSelected
                ? theme.primaryColor
                : Colors.white.withValues(alpha: 0.055),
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
