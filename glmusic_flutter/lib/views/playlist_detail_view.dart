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

class PlaylistDetailView extends StatefulWidget {
  final int playlistId;
  final Playlist? initialPlaylist;

  const PlaylistDetailView({
    super.key,
    required this.playlistId,
    this.initialPlaylist,
  });

  @override
  State<PlaylistDetailView> createState() => _PlaylistDetailViewState();
}

class _PlaylistDetailViewState extends State<PlaylistDetailView> {
  final RustCoreService _core = RustCoreService();
  Playlist? _playlist;
  List<Song> _songs = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _playlist = widget.initialPlaylist;
    _loadPlaylistDetail();
  }

  Future<void> _loadPlaylistDetail() async {
    setState(() => _isLoading = true);
    try {
      final (pl, songs) = await _core.getPlaylistDetail(widget.playlistId);
      if (mounted) {
        setState(() {
          _playlist = pl;
          _songs = songs;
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

    if (_isLoading && _songs.isEmpty) {
      return Center(
        child: CircularProgressIndicator(
          strokeWidth: 2.2,
          valueColor: AlwaysStoppedAnimation<Color>(theme.primaryColor),
        ),
      );
    }

    final pl = _playlist ?? widget.initialPlaylist;
    final coverUrl = pl?.coverImgUrl ?? '';

    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 20, 32, 120),
      children: [
        // Editorial Atmospheric Hero Card
        ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Stack(
            children: [
              if (coverUrl.isNotEmpty)
                Positioned.fill(
                  child: Opacity(
                    opacity: 0.25,
                    child: ImageFiltered(
                      imageFilter: ImageFilter.blur(sigmaX: 48, sigmaY: 48),
                      child: CachedNetworkImage(imageUrl: coverUrl, fit: BoxFit.cover),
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
                    // Cover Art with deep elevation
                    Container(
                      width: 186,
                      height: 186,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.45),
                            blurRadius: 28,
                            offset: const Offset(0, 12),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: coverUrl.isNotEmpty
                            ? CachedNetworkImage(imageUrl: coverUrl, fit: BoxFit.cover)
                            : Container(
                                color: AppColors.surfaceElevated,
                                child: const Icon(Icons.music_note_rounded, size: 60, color: Colors.white24),
                              ),
                      ),
                    ),

                    const SizedBox(width: 28),

                    // Metadata & Actions
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'PLAYLIST',
                            style: TextStyle(
                              color: theme.primaryColor,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.4,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            pl?.name ?? '歌单详情',
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 26,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.4,
                              height: 1.2,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 10),

                          if (pl?.creator != null) ...[
                            Row(
                              children: [
                                if (pl!.creator!['avatarUrl'] != null) ...[
                                  ClipOval(
                                    child: CachedNetworkImage(
                                      imageUrl: pl.creator!['avatarUrl'] as String,
                                      width: 22,
                                      height: 22,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                Text(
                                  pl.creator!['nickname'] as String? ?? '',
                                  style: const TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                if (pl.trackCount != null) ...[
                                  const Text('  ·  ', style: TextStyle(color: AppColors.textSubtle)),
                                  Text(
                                    '共 ${pl.trackCount} 首歌曲',
                                    style: const TextStyle(color: AppColors.textMuted, fontSize: 12.5),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 10),
                          ],

                          if (pl?.description != null && pl!.description!.isNotEmpty)
                            Text(
                              pl.description!,
                              style: const TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 12.5,
                                height: 1.45,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),

                          const SizedBox(height: 18),

                          // Primary & Secondary CTAs
                          Row(
                            children: [
                              ElevatedButton.icon(
                                icon: const Icon(Icons.play_arrow_rounded, size: 20),
                                label: const Text(
                                  '播放全部',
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
                                onPressed: _songs.isEmpty
                                    ? null
                                    : () => player.playSong(_songs[0], newQueue: _songs, index: 0),
                              ),
                              const SizedBox(width: 12),
                              OutlinedButton.icon(
                                icon: const Icon(Icons.shuffle_rounded, size: 17),
                                label: const Text(
                                  '随机播放',
                                  style: TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
                                ),
                                style: OutlinedButton.styleFrom(
                                  backgroundColor: Colors.white.withValues(alpha: 0.06),
                                  foregroundColor: AppColors.textPrimary,
                                  side: const BorderSide(color: AppColors.borderLight, width: 0.8),
                                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(22),
                                  ),
                                ),
                                onPressed: _songs.isEmpty
                                    ? null
                                    : () {
                                        final shuffled = List<Song>.from(_songs)..shuffle();
                                        player.playSong(shuffled[0], newQueue: shuffled, index: 0);
                                      },
                              ),
                            ],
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

        // Table Header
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

        // Song Rows
        ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _songs.length,
          itemBuilder: (ctx, index) {
            return SongRow(
              index: index,
              song: _songs[index],
              queue: _songs,
              showAlbum: true,
              showCover: true,
            );
          },
        ),
      ],
    );
  }
}
