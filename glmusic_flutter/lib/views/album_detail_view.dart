import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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

class AlbumDetailView extends StatefulWidget {
  final int albumId;
  final Album? initialAlbum;

  const AlbumDetailView({super.key, required this.albumId, this.initialAlbum});

  @override
  State<AlbumDetailView> createState() => _AlbumDetailViewState();
}

class _AlbumDetailViewState extends State<AlbumDetailView> {
  final RustCoreService _core = RustCoreService();
  Album? _album;
  List<Song> _songs = [];
  bool _isLoading = true;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _album = widget.initialAlbum;
    _loadAlbum();
  }

  Future<void> _loadAlbum() async {
    final cached = _core.cache.getSync<(Album, List<Song>)>(
      'album_${widget.albumId}',
    );
    if (cached != null) {
      setState(() {
        _album = cached.$1;
        _songs = cached.$2;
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
      final (album, songs) = await _core.getAlbum(widget.albumId);
      if (mounted) {
        setState(() {
          _album = album;
          _songs = songs;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _hasError = _songs.isEmpty;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final accent = context.select<ThemeProvider, Color>((t) => t.primaryColor);
    final player = context.read<PlayerProvider>();

    if (_isLoading && _songs.isEmpty) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(32, 2, 32, 0),
        child: Column(
          children: [
            ShimmerBox(height: 220, borderRadius: 22),
            SizedBox(height: 24),
            SongListSkeleton(itemCount: 8),
          ],
        ),
      );
    }

    if (_hasError && _songs.isEmpty) {
      return ContentStateView(
        icon: Icons.album_outlined,
        title: S.albumLoadFailed,
        actionLabel: S.retry,
        onAction: _loadAlbum,
      );
    }

    final album = _album ?? widget.initialAlbum;
    final coverUrl = album?.picUrl ?? '';

    // Fixed header: hero card + list header stay put, only the
    // song list below scrolls (matches the native detail pages).
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 2, 32, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DetailHeader(
                coverUrl: coverUrl,
                placeholderIcon: Icons.album_rounded,
                eyebrow: 'ALBUM',
                title: album?.name ?? S.albumDetail,
                accent: accent,
                meta: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (album?.artist != null)
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: () {
                            final a = album?.artist;
                            if (a != null) {
                              player.navigateTo(
                                'artistDetail',
                                id: a.id,
                                title: a.name,
                                meta: a,
                              );
                            }
                          },
                          child: Text(
                            album?.artist?.name ?? '',
                            style: TextStyle(
                              color: accent,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        if (album?.publishTime != null) ...[
                          Text(
                            _formatPublishYear(album!.publishTime!),
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12.5,
                            ),
                          ),
                          Text(
                            '  ·  ',
                            style: TextStyle(color: AppColors.textSubtle),
                          ),
                        ],
                        Text(
                          S.songCountTotal(_songs.length),
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                onPlay: _songs.isEmpty
                    ? null
                    : () => player.playSong(
                        _songs[0],
                        newQueue: _songs,
                        index: 0,
                      ),
                onShuffle: _songs.isEmpty
                    ? null
                    : () {
                        final shuffled = List<Song>.from(_songs)..shuffle();
                        player.playSong(
                          shuffled[0],
                          newQueue: shuffled,
                          index: 0,
                        );
                      },
                onDownloadAll: _songs.isEmpty
                    ? null
                    : () => downloadAllWithFeedback(
                        context,
                        _songs,
                        () => context
                            .read<DownloadProvider>()
                            .downloadAll(_songs),
                      ),
              ),
              const SizedBox(height: 22),
              SongListHeader(showCover: false, showAlbum: false),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(32, 0, 32, 120),
            itemCount: _songs.length,
            itemBuilder: (ctx, index) => SongRow(
              index: index,
              song: _songs[index],
              queue: _songs,
              showAlbum: false,
              showCover: false,
            ),
          ),
        ),
      ],
    );
  }

  String _formatPublishYear(int ms) {
    final date = DateTime.fromMillisecondsSinceEpoch(ms);
    return S.releaseDate(date);
  }
}
