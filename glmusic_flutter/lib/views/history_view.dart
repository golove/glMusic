import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../components/shared_ui.dart';
import '../components/song_row.dart';
import '../models/app_theme.dart';
import '../models/music.dart';
import '../providers/player_provider.dart';
import '../l10n/app_strings.dart';
import '../providers/language_provider.dart';

class HistoryView extends StatefulWidget {
  const HistoryView({super.key});

  @override
  State<HistoryView> createState() => _HistoryViewState();
}

class _HistoryViewState extends State<HistoryView> {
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
    final songs = context.select<PlayerProvider, List<Song>>((p) => p.history);
    final player = context.read<PlayerProvider>();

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
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          S.playHistory,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 28,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          S.historyCount(songs.length),
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 13,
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
                      SecondaryPillButton(
                        icon: Icons.delete_outline_rounded,
                        label: S.clearHistory,
                        onPressed: player.clearHistory,
                      ),
                  ],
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
              icon: Icons.history_rounded,
              title: S.noPlayHistory,
              subtitle: S.historyEmptyHint,
            ),
          )
        else if (displayed.isEmpty)
          SliverToBoxAdapter(
            child: ContentStateView(
              icon: Icons.search_off_rounded,
              title: S.noMatchingHistory,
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
