import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../models/app_theme.dart';
import '../models/music.dart';
import '../providers/custom_playlist_provider.dart';
import '../providers/download_provider.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';
import 'shared_ui.dart';
import '../l10n/app_strings.dart';
import '../providers/language_provider.dart';

class SongRow extends StatefulWidget {
  final int index;
  final Song song;
  final List<Song> queue;
  final bool showAlbum;
  final bool showCover;
  final VoidCallback? onRemoveFromCustomPlaylist;

  const SongRow({
    super.key,
    required this.index,
    required this.song,
    required this.queue,
    this.showAlbum = true,
    this.showCover = true,
    this.onRemoveFromCustomPlaylist,
  });

  @override
  State<SongRow> createState() => _SongRowState();
}

class _SongRowState extends State<SongRow> {
  bool _isHovering = false;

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
    final isDownloaded = context.select<DownloadProvider, bool>(
      (p) => p.isDownloaded(widget.song.id),
    );
    final accent = context.select<ThemeProvider, Color>((t) => t.primaryColor);
    final player = context.read<PlayerProvider>();

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovering = true),
      onExit: (_) => setState(() => _isHovering = false),
      child: GestureDetector(
        onTap: () => player.playSong(
          widget.song,
          newQueue: widget.queue,
          index: widget.index,
        ),
        onSecondaryTapDown: (details) =>
            _showContextMenu(context, details.globalPosition, player, accent),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          margin: const EdgeInsets.symmetric(vertical: 1),
          decoration: BoxDecoration(
            color: isCurrent
                ? accent.withValues(alpha: 0.13)
                : (_isHovering
                    ? AppColors.surfaceHover
                    : Colors.transparent),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              // Track Index / Equalizer / Hover Play
              SizedBox(
                width: 34,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _buildLeading(isCurrent, isPlaying, accent),
                ),
              ),
              const SizedBox(width: 4),

              // Cover Thumbnail
              if (widget.showCover) ...[
                CoverImage(
                  url: widget.song.album.picUrl,
                  size: 40,
                  borderRadius: 7,
                ),
                const SizedBox(width: 14),
              ],

              // Song Title
              Expanded(
                flex: 5,
                child: Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          widget.song.name,
                    style: TextStyle(
                      color: isCurrent ? accent : AppColors.textPrimary,
                      fontSize: 14,
                      fontWeight: isCurrent ? FontWeight.w600 : FontWeight.w500,
                      letterSpacing: 0.05,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (isLiked || _isHovering) ...[
                        const SizedBox(width: 7),
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            onTap: () => player.toggleLike(widget.song),
                            child: Icon(
                              isLiked
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              size: 15,
                              color: isLiked
                                  ? accent
                                  : AppColors.textMuted,
                            ),
                          ),
                        ),
                      ],
                      if (isDownloaded) ...[
                        const SizedBox(width: 6),
                        Icon(
                          Icons.arrow_circle_down_rounded,
                          size: 15,
                          color: accent,
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              // Clickable Multi-Artist Links
              Expanded(
                flex: 3,
                child: Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: ArtistLinks(
                    artists: widget.song.artists,
                    fallbackText: widget.song.artistText,
                    style: TextStyle(
                      color: _isHovering
                          ? AppColors.textSecondary
                          : AppColors.textMuted,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ),

              // Clickable Album Name
              if (widget.showAlbum)
                Expanded(
                  flex: 4,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: MouseRegion(
                      cursor: widget.song.album.id > 0
                          ? SystemMouseCursors.click
                          : SystemMouseCursors.basic,
                      child: GestureDetector(
                        onTap: widget.song.album.id > 0
                            ? () {
                                player.navigateTo(
                                  'albumDetail',
                                  id: widget.song.album.id,
                                  title: widget.song.album.name,
                                  meta: widget.song.album,
                                );
                              }
                            : null,
                        child: Text(
                          widget.song.album.name,
                          style: TextStyle(
                            color: _isHovering
                                ? AppColors.textMuted
                                : AppColors.textSubtle,
                            fontSize: 12.5,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                ),

              // Actions + Duration (114: buttons' real tap targets
              // overflowed the old 96 by 14px)
              SizedBox(
                width: 72,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    SizedBox(
                      width: 38,
                      child: Text(
                        widget.song.durationText,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          color: AppColors.textSubtle,
                          fontSize: 12,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    _buildMoreMenu(context, player, accent),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLeading(bool isCurrent, bool isPlaying, Color accent) {
    if (isCurrent) {
      return Icon(
        isPlaying ? Icons.volume_up_rounded : Icons.pause_rounded,
        size: 16,
        color: accent,
      );
    }
    if (_isHovering) {
      return const Icon(
        Icons.play_arrow_rounded,
        size: 19,
        color: Colors.white,
      );
    }
    return Text(
      '${widget.index + 1}',
      style: TextStyle(
        color: AppColors.textSubtle,
        fontSize: 12.5,
        fontFeatures: [FontFeature.tabularFigures()],
      ),
    );
  }

  // Custom overlay menu instead of showMenu/PopupMenuButton: the
  // material menu route crashes the macOS accessibility bridge
  // (AXTree update, process exit) when it pops with semantics
  // enabled, which made every menu action kill the app.
  void _showContextMenu(
    BuildContext context,
    Offset globalPos,
    PlayerProvider player,
    Color accent,
  ) {
    _showOverlayMenu(context, globalPos, player);
  }

  Widget _buildMoreMenu(
    BuildContext context,
    PlayerProvider player,
    Color accent,
  ) {
    return Builder(
      builder: (ctx) => IconButton(
        icon: Icon(
          Icons.more_horiz_rounded,
          size: 16,
          color: _isHovering ? AppColors.textSecondary : Colors.transparent,
        ),
        tooltip: S.moreOptions,
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        style: IconButton.styleFrom(
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
        onPressed: () {
          final box = ctx.findRenderObject() as RenderBox?;
          if (box == null) return;
          final pos = box.localToGlobal(Offset(box.size.width, box.size.height));
          _showOverlayMenu(context, pos, player, alignRight: true);
        },
      ),
    );
  }

  void _showOverlayMenu(
    BuildContext context,
    Offset globalPos,
    PlayerProvider player, {
    bool alignRight = false,
  }) {
    final entries = _buildMenuEntries(
      context.read<CustomPlaylistProvider>().playlists,
      context.read<DownloadProvider>(),
    );
    final overlay = Overlay.of(context);
    final screen = MediaQuery.sizeOf(context);
    const menuWidth = 224.0;
    final menuHeight =
        entries.fold<double>(16, (h, e) => h + (e.divider ? 9 : 36));
    var left = alignRight ? globalPos.dx - menuWidth : globalPos.dx;
    var top = globalPos.dy;
    left = left.clamp(8.0, screen.width - menuWidth - 8);
    top = top.clamp(8.0, screen.height - menuHeight - 8);

    late OverlayEntry entry;
    void close() {
      if (entry.mounted) entry.remove();
    }

    entry = OverlayEntry(
      builder: (ctx) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: close,
              onSecondaryTap: close,
            ),
          ),
          Positioned(
            left: left,
            top: top,
            width: menuWidth,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 130),
              curve: Curves.easeOutCubic,
              builder: (ctx, t, child) => Opacity(
                opacity: t,
                child: Transform.scale(
                  scale: 0.96 + 0.04 * t,
                  alignment: Alignment.topLeft,
                  child: child,
                ),
              ),
              child: Material(
                color: AppColors.surfaceElevated,
                elevation: 16,
                shadowColor: Colors.black.withValues(alpha: 0.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                      color: AppColors.borderLight, width: 0.8),
                ),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final e in entries)
                        if (e.divider)
                          Padding(
                            padding: EdgeInsets.symmetric(vertical: 4),
                            child: Divider(
                              height: 1,
                              color: AppColors.borderLight,
                            ),
                          )
                        else
                          _OverlayMenuRow(
                            entry: e,
                            onTap: e.enabled
                                ? () {
                                    close();
                                    if (context.mounted) {
                                      _handleMenuAction(
                                          context, e.value, player);
                                    }
                                  }
                                : null,
                          ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    overlay.insert(entry);
  }

  List<_MenuEntry> _buildMenuEntries(
    List<CustomPlaylist> customPlaylists,
    DownloadProvider downloads,
  ) {
    return [
      _MenuEntry('play', S.playNow, Icons.play_arrow_rounded),
      _MenuEntry('next', S.playNext, Icons.playlist_play_rounded),
      _MenuEntry('queue', S.addToQueue, Icons.queue_music_rounded),
      _downloadMenuEntry(downloads),
      if (customPlaylists.isNotEmpty) ...[
        const _MenuEntry.divider(),
        for (final cp in customPlaylists.take(6))
          _MenuEntry('add_cp:${cp.id}', S.addToPlaylistNamed(cp.name),
              Icons.playlist_add_rounded),
      ],
      if (widget.onRemoveFromCustomPlaylist != null) ...[
        const _MenuEntry.divider(),
        _MenuEntry('remove_cp', S.removeFromThisPlaylist,
            Icons.remove_circle_outline_rounded),
      ],
      const _MenuEntry.divider(),
      if (widget.song.artists.isNotEmpty)
        _MenuEntry('artist', S.viewArtist, Icons.person_outline_rounded),
      if (widget.song.album.id > 0)
        _MenuEntry('album', S.viewAlbum, Icons.album_outlined),
      const _MenuEntry.divider(),
      _MenuEntry('copy', S.copySongInfo, Icons.copy_rounded),
    ];
  }

  _MenuEntry _downloadMenuEntry(DownloadProvider downloads) {
    if (downloads.isDownloading(widget.song.id)) {
      return _MenuEntry('', S.downloading, null,
          enabled: false, spinner: true);
    }
    if (downloads.isDownloaded(widget.song.id)) {
      return _MenuEntry(
        'delete_download',
        S.deleteDownload,
        Icons.delete_outline_rounded,
      );
    }
    return _MenuEntry('download', S.downloadSong, Icons.download_rounded);
  }

  void _handleMenuAction(
    BuildContext context,
    String val,
    PlayerProvider player,
  ) {
    if (val.startsWith('add_cp:')) {
      final cpId = val.substring('add_cp:'.length);
      final added = context.read<CustomPlaylistProvider>().addSong(cpId, widget.song);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(added ? S.addedToCustomPlaylist : S.alreadyInPlaylist),
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }

    switch (val) {
      case 'play':
        player.playSong(
          widget.song,
          newQueue: widget.queue,
          index: widget.index,
        );
        break;
      case 'next':
        player.playNext(widget.song);
        break;
      case 'queue':
        player.addToQueue(widget.song);
        break;
      case 'download':
        _startDownload(context, player);
        break;
      case 'delete_download':
        _confirmDeleteDownload(context);
        break;
      case 'remove_cp':
        widget.onRemoveFromCustomPlaylist?.call();
        break;
      case 'artist':
        if (widget.song.artists.isNotEmpty) {
          final a = widget.song.artists[0];
          player.navigateTo('artistDetail', id: a.id, title: a.name, meta: a);
        }
        break;
      case 'album':
        player.navigateTo(
          'albumDetail',
          id: widget.song.album.id,
          title: widget.song.album.name,
          meta: widget.song.album,
        );
        break;
      case 'copy':
        Clipboard.setData(
          ClipboardData(
            text: '${widget.song.name} - ${widget.song.artistText}',
          ),
        );
        break;
    }
  }

  Future<void> _startDownload(
    BuildContext context,
    PlayerProvider player,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final downloads = context.read<DownloadProvider>();
    messenger.showSnackBar(
      SnackBar(
        content: Text(S.downloadStarted(widget.song.name)),
        duration: const Duration(seconds: 2),
      ),
    );
    final ok = await downloads.download(
      widget.song,
      quality: player.soundQuality,
    );
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? S.downloadDone(widget.song.name)
              : S.downloadFailed(widget.song.name),
        ),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _confirmDeleteDownload(BuildContext context) async {
    final accent = context.read<ThemeProvider>().primaryColor;
    final confirmed = await showGlassConfirm(
      context,
      title: S.deleteDownload,
      content: S.deleteDownloadConfirm(widget.song.name),
      confirmLabel: S.deleteDownload,
      accent: accent,
    );
    if (confirmed && context.mounted) {
      await context.read<DownloadProvider>().delete(widget.song.id);
    }
  }
}

class _MenuEntry {
  final String value;
  final String label;
  final IconData? icon;
  final bool enabled;
  final bool spinner;
  final bool divider;

  const _MenuEntry(
    this.value,
    this.label,
    this.icon, {
    this.enabled = true,
    this.spinner = false,
  }) : divider = false;

  const _MenuEntry.divider()
      : value = '',
        label = '',
        icon = null,
        enabled = false,
        spinner = false,
        divider = true;
}

class _OverlayMenuRow extends StatefulWidget {
  final _MenuEntry entry;
  final VoidCallback? onTap;

  const _OverlayMenuRow({required this.entry, required this.onTap});

  @override
  State<_OverlayMenuRow> createState() => _OverlayMenuRowState();
}

class _OverlayMenuRowState extends State<_OverlayMenuRow> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final e = widget.entry;
    return MouseRegion(
      cursor: e.enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          color: _hovering && e.enabled
              ? AppColors.surfaceHover
              : Colors.transparent,
          child: Row(
            children: [
              if (e.spinner)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(
                  e.icon,
                  size: 16,
                  color: e.enabled
                      ? AppColors.textSecondary
                      : AppColors.textMuted,
                ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  e.label,
                  style: TextStyle(
                    color: e.enabled
                        ? AppColors.textPrimary
                        : AppColors.textMuted,
                    fontSize: 12.5,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
