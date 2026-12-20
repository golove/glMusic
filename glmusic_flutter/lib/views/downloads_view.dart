import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../components/shared_ui.dart';
import '../l10n/app_strings.dart';
import '../models/app_theme.dart';
import '../models/music.dart';
import '../providers/download_provider.dart';
import '../providers/language_provider.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';

/// Local & Downloads: fixed header with download stats (count +
/// total size, like the native page), only the list scrolls.
/// Downloaded songs play from disk, covers come from the saved
/// local files, and each song can be deleted with confirmation.
class DownloadsView extends StatefulWidget {
  const DownloadsView({super.key});

  @override
  State<DownloadsView> createState() => _DownloadsViewState();
}

class _DownloadsViewState extends State<DownloadsView> {
  final TextEditingController _filterCtrl = TextEditingController();
  String _filterQuery = '';

  @override
  void dispose() {
    _filterCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final downloads = context.watch<DownloadProvider>();
    final player = context.read<PlayerProvider>();
    final theme = context.watch<ThemeProvider>();

    final entries = downloads.entries;
    final q = _filterQuery.trim().toLowerCase();
    final displayed = q.isEmpty
        ? entries
        : entries
            .where((e) =>
                e.song.name.toLowerCase().contains(q) ||
                e.song.artistText.toLowerCase().contains(q) ||
                e.song.album.name.toLowerCase().contains(q))
            .toList();
    final displayedSongs = displayed.map((e) => e.song).toList();
    final downloading = downloads.downloadingSongs;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 2, 32, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      theme.primaryColor.withValues(alpha: 0.22),
                      AppColors.surface,
                    ],
                  ),
                  borderRadius: BorderRadius.circular(22),
                  border:
                      Border.all(color: AppColors.borderSubtle, width: 0.8),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: theme.gradientColors,
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [
                          BoxShadow(
                            color: theme.primaryColor.withValues(alpha: 0.4),
                            blurRadius: 20,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.download_rounded,
                        color: Colors.white,
                        size: 34,
                      ),
                    ),
                    const SizedBox(width: 22),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'LIBRARY',
                          style: TextStyle(
                            color:
                                theme.highlightColor.withValues(alpha: 0.85),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.4,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          S.localAndDownloads,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          S.downloadsStats(
                            downloads.count,
                            DownloadProvider.formatBytes(downloads.totalBytes),
                          ),
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    if (entries.length > 6) ...[
                      QuickFilterBar(
                        controller: _filterCtrl,
                        onChanged: (v) => setState(() => _filterQuery = v),
                      ),
                      const SizedBox(width: 12),
                    ],
                    if (displayedSongs.isNotEmpty)
                      PrimaryPillButton(
                        icon: Icons.play_arrow_rounded,
                        label: S.playAll,
                        color: theme.primaryColor,
                        onPressed: () => player.playSong(
                          displayedSongs[0],
                          newQueue: displayedSongs,
                          index: 0,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              if (displayed.isNotEmpty || downloading.isNotEmpty)
                SongListHeader(showCover: true, showAlbum: true),
            ],
          ),
        ),
        Expanded(
          child: entries.isEmpty && downloading.isEmpty
              ? ContentStateView(
                  icon: Icons.download_rounded,
                  title: S.noDownloads,
                  subtitle: S.noDownloadsHint,
                )
              : displayed.isEmpty && downloading.isEmpty
                  ? ContentStateView(
                      icon: Icons.search_off_rounded,
                      title: S.noMatchingDownloads,
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(32, 0, 32, 120),
                      itemCount: downloading.length + displayed.length,
                      itemBuilder: (ctx, index) {
                        if (index < downloading.length) {
                          final song = downloading[index];
                          return _DownloadingRow(
                            song: song,
                            progress: downloads.progressFor(song.id),
                            accent: theme.primaryColor,
                          );
                        }
                        final entryIndex = index - downloading.length;
                        final entry = displayed[entryIndex];
                        return _DownloadedRow(
                          index: entryIndex,
                          entry: entry,
                          coverPath: downloads.coverPathFor(entry),
                          queue: displayedSongs,
                          accent: theme.primaryColor,
                          onDelete: () => _confirmDelete(context, entry),
                        );
                      },
                    ),
        ),
      ],
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    DownloadedSong entry,
  ) async {
    final accent = context.read<ThemeProvider>().primaryColor;
    final confirmed = await showGlassConfirm(
      context,
      title: S.deleteDownload,
      content: S.deleteDownloadConfirm(entry.song.name),
      confirmLabel: S.deleteDownload,
      accent: accent,
    );
    if (confirmed && context.mounted) {
      await context.read<DownloadProvider>().delete(entry.song.id);
    }
  }
}

class _DownloadingRow extends StatelessWidget {
  final Song song;
  final double? progress;
  final Color accent;

  const _DownloadingRow({
    required this.song,
    required this.progress,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final pct = progress == null ? null : (progress! * 100).round();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      margin: const EdgeInsets.symmetric(vertical: 1),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: Align(
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  value: progress != null && progress! > 0 ? progress : null,
                  strokeWidth: 2,
                  color: accent,
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          CoverImage(url: song.album.picUrl, size: 40, borderRadius: 7),
          const SizedBox(width: 14),
          Expanded(
            flex: 5,
            child: Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    song.name,
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: progress != null && progress! > 0 ? progress : null,
                      minHeight: 4,
                      backgroundColor: Colors.white.withValues(alpha: 0.08),
                      color: accent,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              song.artistText,
              style:
                  TextStyle(color: AppColors.textMuted, fontSize: 12.5),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          SizedBox(
            width: 114,
            child: Text(
              pct == null ? S.downloading : '${S.downloading} $pct%',
              textAlign: TextAlign.right,
              style: TextStyle(color: accent, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

class _DownloadedRow extends StatefulWidget {
  final int index;
  final DownloadedSong entry;
  final String? coverPath;
  final List<Song> queue;
  final Color accent;
  final VoidCallback onDelete;

  const _DownloadedRow({
    required this.index,
    required this.entry,
    required this.coverPath,
    required this.queue,
    required this.accent,
    required this.onDelete,
  });

  @override
  State<_DownloadedRow> createState() => _DownloadedRowState();
}

class _DownloadedRowState extends State<_DownloadedRow> {
  bool _isHovering = false;

  @override
  Widget build(BuildContext context) {
    final song = widget.entry.song;
    final isCurrent = context.select<PlayerProvider, bool>(
      (p) => p.currentSong?.id == song.id,
    );
    final isPlaying = context.select<PlayerProvider, bool>(
      (p) => p.currentSong?.id == song.id && p.isPlaying,
    );
    final player = context.read<PlayerProvider>();

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovering = true),
      onExit: (_) => setState(() => _isHovering = false),
      child: GestureDetector(
        onTap: () => player.playSong(
          song,
          newQueue: widget.queue,
          index: widget.index,
        ),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          margin: const EdgeInsets.symmetric(vertical: 1),
          decoration: BoxDecoration(
            color: isCurrent
                ? widget.accent.withValues(alpha: 0.13)
                : (_isHovering
                    ? Colors.white.withValues(alpha: 0.055)
                    : Colors.transparent),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 34,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: isCurrent
                      ? EqualizerIndicator(
                          isPlaying: isPlaying,
                          color: widget.accent,
                          size: 14,
                        )
                      : _isHovering
                          ? const Icon(
                              Icons.play_arrow_rounded,
                              size: 19,
                              color: Colors.white,
                            )
                          : Text(
                              '${widget.index + 1}',
                              style: TextStyle(
                                color: AppColors.textSubtle,
                                fontSize: 12.5,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                ),
              ),
              const SizedBox(width: 4),
              _buildCover(song),
              const SizedBox(width: 14),
              Expanded(
                flex: 5,
                child: Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Text(
                    song.name,
                    style: TextStyle(
                      color:
                          isCurrent ? widget.accent : AppColors.textPrimary,
                      fontSize: 13.5,
                      fontWeight:
                          isCurrent ? FontWeight.w600 : FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Text(
                    song.artistText,
                    style: TextStyle(
                      color: _isHovering
                          ? AppColors.textSecondary
                          : AppColors.textMuted,
                      fontSize: 12.5,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              Expanded(
                flex: 4,
                child: Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Text(
                    song.album.name,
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
              SizedBox(
                width: 150,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      DownloadProvider.formatBytes(widget.entry.sizeBytes),
                      style: TextStyle(
                        color: AppColors.textSubtle,
                        fontSize: 12,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 38,
                      child: Text(
                        song.durationText,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          color: AppColors.textSubtle,
                          fontSize: 12,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 16,
                        color: _isHovering
                            ? AppColors.textSecondary
                            : Colors.transparent,
                      ),
                      onPressed: widget.onDelete,
                      tooltip: S.deleteDownload,
                      padding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                      style: IconButton.styleFrom(
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      constraints:
                          const BoxConstraints(minWidth: 26, minHeight: 26),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCover(Song song) {
    final coverPath = widget.coverPath;
    if (coverPath == null) {
      return CoverImage(url: song.album.picUrl, size: 40, borderRadius: 7);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(7),
      child: Image.file(
        File(coverPath),
        width: 40,
        height: 40,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) =>
            CoverImage(url: song.album.picUrl, size: 40, borderRadius: 7),
      ),
    );
  }
}
