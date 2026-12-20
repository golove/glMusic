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
  final TextEditingController _filterCtrl = TextEditingController();

  Playlist? _playlist;
  List<Song> _songs = [];
  String _filterQuery = '';
  bool _isLoading = true;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _playlist = widget.initialPlaylist;
    _loadPlaylistDetail();
  }

  @override
  void dispose() {
    _filterCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadPlaylistDetail() async {
    final cached = _core.cache.getSync<(Playlist, List<Song>)>(
      'playlist_detail_${widget.playlistId}',
    );
    if (cached != null) {
      setState(() {
        _playlist = cached.$1;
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
      final (pl, songs) = await _core.getPlaylistDetail(widget.playlistId);
      if (mounted) {
        setState(() {
          _playlist = pl;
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

  List<Song> get _filteredSongs {
    final q = _filterQuery.trim().toLowerCase();
    if (q.isEmpty) return _songs;
    return _songs
        .where(
          (s) =>
              s.name.toLowerCase().contains(q) ||
              s.artistText.toLowerCase().contains(q) ||
              s.album.name.toLowerCase().contains(q),
        )
        .toList();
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
        icon: Icons.queue_music_rounded,
        title: S.playlistLoadFailed,
        actionLabel: S.retry,
        onAction: _loadPlaylistDetail,
      );
    }

    final pl = _playlist ?? widget.initialPlaylist;
    final coverUrl = pl?.coverImgUrl ?? '';
    final displayed = _filteredSongs;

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
              // Hero Card
              DetailHeader(
                coverUrl: coverUrl,
                eyebrow: 'PLAYLISTS',
                title: pl?.name ?? S.playlistDetail,
                description: pl?.description,
                accent: accent,
                meta: pl?.trackCount == null
                    ? null
                    : Text(
                        S.playlistSongCount(pl!.trackCount!),
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 13,
                        ),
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
              SongListHeader(showCover: true, showAlbum: true),
            ],
          ),
        ),
        Expanded(
          child: displayed.isEmpty
              ? ContentStateView(
                  icon: Icons.search_off_rounded,
                  title: S.noMatchingSongsInList,
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(32, 0, 32, 120),
                  itemCount: displayed.length,
                  itemBuilder: (ctx, index) => SongRow(
                    index: index,
                    song: displayed[index],
                    queue: displayed,
                    showAlbum: true,
                    showCover: true,
                  ),
                ),
        ),
      ],
    );
  }
}
