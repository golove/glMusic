import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../components/shared_ui.dart';
import '../components/song_row.dart';
import '../models/app_theme.dart';
import '../models/music.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';
import '../l10n/app_strings.dart';
import '../providers/language_provider.dart';

class FavoritesView extends StatefulWidget {
  const FavoritesView({super.key});

  @override
  State<FavoritesView> createState() => _FavoritesViewState();
}

class _FavoritesViewState extends State<FavoritesView> {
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
    final songs =
        context.select<PlayerProvider, List<Song>>((p) => p.favorites);
    final player = context.read<PlayerProvider>();
    final theme = context.watch<ThemeProvider>();

    final q = _filterQuery.trim().toLowerCase();
    final displayed = q.isEmpty
        ? songs
        : songs
            .where((s) =>
                s.name.toLowerCase().contains(q) ||
                s.artistText.toLowerCase().contains(q) ||
                s.album.name.toLowerCase().contains(q))
            .toList();

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(32, 2, 32, 0),
          sliver: SliverToBoxAdapter(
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
                          Icons.favorite_rounded,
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
                              color: theme.highlightColor
                                  .withValues(alpha: 0.85),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.4,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            S.likedMusic,
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            S.favoritesCount(songs.length),
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      if (songs.length > 6) ...[
                        QuickFilterBar(
                          controller: _filterCtrl,
                          onChanged: (v) => setState(() => _filterQuery = v),
                        ),
                        const SizedBox(width: 12),
                      ],
                      if (songs.isNotEmpty)
                        PrimaryPillButton(
                          icon: Icons.play_arrow_rounded,
                          label: S.playAll,
                          color: theme.primaryColor,
                          onPressed: () => player.playSong(
                            songs[0],
                            newQueue: songs,
                            index: 0,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                if (displayed.isNotEmpty)
                  SongListHeader(showCover: true, showAlbum: true),
              ],
            ),
          ),
        ),
        if (songs.isEmpty)
          SliverToBoxAdapter(
            child: ContentStateView(
              icon: Icons.favorite_border_rounded,
              title: S.noLikedSongs,
              subtitle: S.noLikedSongsHint,
            ),
          )
        else if (displayed.isEmpty)
          SliverToBoxAdapter(
            child: ContentStateView(
              icon: Icons.search_off_rounded,
              title: S.noMatchingLikedSongs,
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(32, 0, 32, 120),
            sliver: SliverList.builder(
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
