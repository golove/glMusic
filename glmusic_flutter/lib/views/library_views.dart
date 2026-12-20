import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../components/shared_ui.dart';
import '../l10n/app_strings.dart';
import '../models/app_theme.dart';
import '../models/music.dart';
import '../providers/download_provider.dart';
import '../providers/player_provider.dart';

/// Artists / Albums library pages (native sidebar entries), aggregated
/// from liked songs, play history and downloads.
List<Song> _librarySongs(BuildContext context) {
  final player = context.watch<PlayerProvider>();
  final downloads = context.watch<DownloadProvider>();
  final seen = <int>{};
  final songs = <Song>[];
  for (final s in [...player.favorites, ...player.history, ...downloads.songs]) {
    if (seen.add(s.id)) songs.add(s);
  }
  return songs;
}

class ArtistsView extends StatelessWidget {
  const ArtistsView({super.key});

  @override
  Widget build(BuildContext context) {
    final songs = _librarySongs(context);
    final counts = <int, int>{};
    final artists = <int, Artist>{};
    final covers = <int, String>{};
    for (final s in songs) {
      for (final a in s.artists) {
        if (a.id <= 0) continue;
        counts[a.id] = (counts[a.id] ?? 0) + 1;
        artists[a.id] = a;
        if (a.picUrl.isNotEmpty) {
          covers[a.id] = a.picUrl;
        } else {
          covers.putIfAbsent(a.id, () => s.album.picUrl);
        }
      }
    }
    final ids = artists.keys.toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    return _LibraryGrid(
      title: S.artists,
      subtitle: S.artistsCount(ids.length),
      emptyTitle: S.noArtistsYet,
      emptySubtitle: S.libraryEmptyHint,
      itemCount: ids.length,
      itemBuilder: (ctx, i) {
        final a = artists[ids[i]]!;
        return _LibraryCard(
          coverUrl: covers[a.id] ?? '',
          circular: true,
          title: a.name,
          subtitle: S.playlistSongCount(counts[a.id]!),
          onTap: () => ctx.read<PlayerProvider>().navigateTo(
                'artistDetail',
                id: a.id,
                title: a.name,
              ),
        );
      },
    );
  }
}

class AlbumsView extends StatelessWidget {
  const AlbumsView({super.key});

  @override
  Widget build(BuildContext context) {
    final songs = _librarySongs(context);
    final counts = <int, int>{};
    final albums = <int, Album>{};
    final artistNames = <int, String>{};
    for (final s in songs) {
      final al = s.album;
      if (al.id <= 0) continue;
      counts[al.id] = (counts[al.id] ?? 0) + 1;
      albums[al.id] = al;
      artistNames.putIfAbsent(al.id, () => s.artistText);
    }
    final ids = albums.keys.toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    return _LibraryGrid(
      title: S.albums,
      subtitle: S.albumsCount(ids.length),
      emptyTitle: S.noAlbumsYet,
      emptySubtitle: S.libraryEmptyHint,
      itemCount: ids.length,
      itemBuilder: (ctx, i) {
        final al = albums[ids[i]]!;
        return _LibraryCard(
          coverUrl: al.picUrl,
          circular: false,
          title: al.name,
          subtitle: artistNames[al.id] ?? '',
          onTap: () => ctx.read<PlayerProvider>().navigateTo(
                'albumDetail',
                id: al.id,
                title: al.name,
                meta: al,
              ),
        );
      },
    );
  }
}

class _LibraryGrid extends StatelessWidget {
  final String title;
  final String subtitle;
  final String emptyTitle;
  final String emptySubtitle;
  final int itemCount;
  final Widget Function(BuildContext, int) itemBuilder;

  const _LibraryGrid({
    required this.title,
    required this.subtitle,
    required this.emptyTitle,
    required this.emptySubtitle,
    required this.itemCount,
    required this.itemBuilder,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 2, 32, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 27,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Expanded(
          child: itemCount == 0
              ? ContentStateView(
                  icon: Icons.library_music_rounded,
                  title: emptyTitle,
                  subtitle: emptySubtitle,
                )
              : LayoutBuilder(
                  builder: (ctx, constraints) {
                    final columns =
                        ((constraints.maxWidth - 64) / 172).floor().clamp(4, 6);
                    return GridView.builder(
                      padding: const EdgeInsets.fromLTRB(32, 0, 32, 120),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: 18,
                        mainAxisSpacing: 22,
                        childAspectRatio: 0.78,
                      ),
                      itemCount: itemCount,
                      itemBuilder: itemBuilder,
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _LibraryCard extends StatefulWidget {
  final String coverUrl;
  final bool circular;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _LibraryCard({
    required this.coverUrl,
    required this.circular,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  State<_LibraryCard> createState() => _LibraryCardState();
}

class _LibraryCardState extends State<_LibraryCard> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Column(
          crossAxisAlignment:
              widget.circular ? CrossAxisAlignment.center : CrossAxisAlignment.start,
          children: [
            AnimatedScale(
              scale: _hovering ? 1.03 : 1.0,
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOut,
              child: AspectRatio(
                aspectRatio: 1,
                child: CoverImage(
                  url: widget.coverUrl,
                  size: 160,
                  borderRadius: widget.circular ? 80 : 12,
                  placeholderIcon: widget.circular
                      ? Icons.person_rounded
                      : Icons.album_rounded,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: widget.circular ? TextAlign.center : TextAlign.left,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              widget.subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: widget.circular ? TextAlign.center : TextAlign.left,
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
