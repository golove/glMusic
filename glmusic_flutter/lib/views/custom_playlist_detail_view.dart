import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../components/shared_ui.dart';
import '../components/song_row.dart';
import '../models/app_theme.dart';
import '../models/music.dart';
import '../providers/custom_playlist_provider.dart';
import '../providers/download_provider.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';
import '../l10n/app_strings.dart';
import '../providers/language_provider.dart';

class CustomPlaylistDetailView extends StatefulWidget {
  final String playlistId;

  const CustomPlaylistDetailView({super.key, required this.playlistId});

  @override
  State<CustomPlaylistDetailView> createState() =>
      _CustomPlaylistDetailViewState();
}

class _CustomPlaylistDetailViewState extends State<CustomPlaylistDetailView> {
  final TextEditingController _filterCtrl = TextEditingController();
  String _filterQuery = '';

  @override
  void dispose() {
    _filterCtrl.dispose();
    super.dispose();
  }

  void _showRenameDialog(CustomPlaylist playlist) {
    final nameCtrl = TextEditingController(text: playlist.name);
    final descCtrl = TextEditingController(text: playlist.description);
    final accent = context.read<ThemeProvider>().primaryColor;

    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.62),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: GlassSurface(
          borderRadius: 20,
          blurSigma: 28,
          tintColor: AppColors.surfaceElevated.withValues(alpha: 0.94),
          padding: const EdgeInsets.all(22),
          child: SizedBox(
            width: 320,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  S.editPlaylistInfo,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13.5,
                  ),
                  cursorColor: accent,
                  decoration: InputDecoration(
                    hintText: S.playlistName,
                    hintStyle: TextStyle(color: AppColors.textSubtle),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.06),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13,
                  ),
                  cursorColor: accent,
                  decoration: InputDecoration(
                    hintText: S.playlistDescription,
                    hintStyle: TextStyle(color: AppColors.textSubtle),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.06),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.textMuted,
                      ),
                      child: Text(S.cancel),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () {
                        context.read<CustomPlaylistProvider>().renamePlaylist(
                          playlist.id,
                          nameCtrl.text,
                          description: descCtrl.text,
                        );
                        Navigator.of(ctx).pop();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      child: Text(S.save),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final cpProvider = context.watch<CustomPlaylistProvider>();
    final playlist = cpProvider.byId(widget.playlistId);
    final theme = context.watch<ThemeProvider>();
    final player = context.read<PlayerProvider>();

    if (playlist == null) {
      return ContentStateView(
        icon: Icons.queue_music_rounded,
        title: S.playlistNotFound,
        actionLabel: S.backToHome,
        onAction: () => player.navigateTo('home'),
      );
    }

    final coverUrl = playlist.coverUrl ?? '';
    final songs = playlist.songs;
    final q = _filterQuery.trim().toLowerCase();
    final displayed = q.isEmpty
        ? songs
        : songs
              .where(
                (s) =>
                    s.name.toLowerCase().contains(q) ||
                    s.artistText.toLowerCase().contains(q) ||
                    s.album.name.toLowerCase().contains(q),
              )
              .toList();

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
                placeholderIcon: Icons.queue_music_rounded,
                eyebrow: 'CUSTOM PLAYLIST',
                title: playlist.name,
                description: playlist.description.isEmpty
                    ? null
                    : playlist.description,
                accent: theme.primaryColor,
                meta: Text(
                  S.customPlaylistSongCount(songs.length),
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12.5,
                  ),
                ),
                onPlay: songs.isEmpty
                    ? null
                    : () => player.playSong(
                        songs[0],
                        newQueue: songs,
                        index: 0,
                      ),
                onShuffle: songs.isEmpty
                    ? null
                    : () {
                        final shuffled = List<Song>.from(songs)..shuffle();
                        player.playSong(
                          shuffled[0],
                          newQueue: shuffled,
                          index: 0,
                        );
                      },
                onDownloadAll: songs.isEmpty
                    ? null
                    : () => downloadAllWithFeedback(
                        context,
                        songs,
                        () => context
                            .read<DownloadProvider>()
                            .downloadAll(songs),
                      ),
                extraActions: [
                  SecondaryPillButton(
                    icon: Icons.edit_outlined,
                    label: S.edit,
                    onPressed: () => _showRenameDialog(playlist),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              if (displayed.isNotEmpty)
                SongListHeader(showCover: true, showAlbum: true),
            ],
          ),
        ),
        Expanded(
          child: songs.isEmpty
              ? ContentStateView(
                  icon: Icons.library_add_rounded,
                  title: S.playlistEmpty,
                  subtitle: S.playlistEmptyHint,
                )
              : displayed.isEmpty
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
                    onRemoveFromCustomPlaylist: () {
                      cpProvider.removeSong(playlist.id, displayed[index].id);
                    },
                  ),
                ),
        ),
      ],
    );
  }
}
