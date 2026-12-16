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

class AlbumDetailView extends StatefulWidget {
  final int albumId;
  final Album? initialAlbum;

  const AlbumDetailView({
    super.key,
    required this.albumId,
    this.initialAlbum,
  });

  @override
  State<AlbumDetailView> createState() => _AlbumDetailViewState();
}

class _AlbumDetailViewState extends State<AlbumDetailView> {
  final RustCoreService _core = RustCoreService();
  Album? _album;
  List<Song> _songs = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _album = widget.initialAlbum;
    _loadAlbum();
  }

  Future<void> _loadAlbum() async {
    setState(() => _isLoading = true);
    try {
      final (album, songs) = await _core.getAlbum(widget.albumId);
      if (mounted) {
        setState(() {
          _album = album;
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

    final album = _album ?? widget.initialAlbum;
    final coverUrl = album?.picUrl ?? '';

    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 20, 32, 120),
      children: [
        // Editorial Atmospheric Album Hero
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
                                child: const Icon(Icons.album_rounded, size: 60, color: Colors.white24),
                              ),
                      ),
                    ),

                    const SizedBox(width: 28),

                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'ALBUM',
                            style: TextStyle(
                              color: theme.primaryColor,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.4,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            album?.name ?? '专辑详情',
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

                          if (album?.artist != null) ...[
                            MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                onTap: () {
                                  final a = album?.artist;
                                  if (a != null) {
                                    player.navigateTo('artistDetail', id: a.id, meta: a);
                                  }
                                },
                                child: Text(
                                  album?.artist?.name ?? '',
                                  style: TextStyle(
                                    color: theme.primaryColor,
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                          ],

                          Row(
                            children: [
                              if (album?.publishTime != null) ...[
                                Text(
                                  _formatPublishYear(album!.publishTime!),
                                  style: const TextStyle(color: AppColors.textMuted, fontSize: 12.5),
                                ),
                                const Text('  ·  ', style: TextStyle(color: AppColors.textSubtle)),
                              ],
                              Text(
                                '共 ${_songs.length} 首歌',
                                style: const TextStyle(color: AppColors.textMuted, fontSize: 12.5),
                              ),
                            ],
                          ),

                          const SizedBox(height: 20),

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

        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              SizedBox(width: 34, child: Text('#', style: TextStyle(color: AppColors.textSubtle, fontSize: 11.5))),
              SizedBox(width: 4),
              Expanded(flex: 5, child: Text('歌曲', style: TextStyle(color: AppColors.textSubtle, fontSize: 11.5))),
              Expanded(flex: 3, child: Text('歌手', style: TextStyle(color: AppColors.textSubtle, fontSize: 11.5))),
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
          itemCount: _songs.length,
          itemBuilder: (ctx, index) {
            return SongRow(
              index: index,
              song: _songs[index],
              queue: _songs,
              showAlbum: false,
              showCover: false,
            );
          },
        ),
      ],
    );
  }

  String _formatPublishYear(int ms) {
    final date = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${date.year}年${date.month}月${date.day}日 发行';
  }
}
