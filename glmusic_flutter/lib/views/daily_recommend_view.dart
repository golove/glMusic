import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../components/shared_ui.dart';
import '../components/song_row.dart';
import '../models/app_theme.dart';
import '../models/music.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';
import '../services/rust_core_service.dart';
import '../l10n/app_strings.dart';
import '../providers/language_provider.dart';

class DailyRecommendView extends StatefulWidget {
  const DailyRecommendView({super.key});

  @override
  State<DailyRecommendView> createState() => _DailyRecommendViewState();
}

class _DailyRecommendViewState extends State<DailyRecommendView> {
  final RustCoreService _core = RustCoreService();
  List<Song> _songs = [];
  bool _isLoading = true;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _loadDailySongs();
  }

  Future<void> _loadDailySongs() async {
    final cached = _core.cache.getSync<List<Song>>('daily_songs');
    if (cached != null) {
      setState(() {
        _songs = cached;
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
      final songs = await _core.getDailyRecommendSongs();
      if (mounted) {
        setState(() {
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
    final player = context.read<PlayerProvider>();
    final theme = context.watch<ThemeProvider>();
    final now = DateTime.now();

    if (_isLoading) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(32, 2, 32, 0),
        child: Column(
          children: [
            ShimmerBox(height: 170, borderRadius: 22),
            SizedBox(height: 24),
            SongListSkeleton(itemCount: 8),
          ],
        ),
      );
    }

    if (_hasError) {
      return ContentStateView(
        icon: Icons.auto_awesome_rounded,
        title: S.dailyLoadFailed,
        subtitle: S.dailyLoginHint,
        actionLabel: S.retry,
        onAction: _loadDailySongs,
      );
    }

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(32, 2, 32, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(26),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        theme.primaryColor.withValues(alpha: 0.25),
                        theme.currentTheme.ambientDeep.withValues(alpha: 0.55),
                        AppColors.surface,
                      ],
                    ),
                    borderRadius: BorderRadius.circular(22),
                    border:
                        Border.all(color: AppColors.borderSubtle, width: 0.8),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 96,
                        height: 96,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: theme.gradientColors,
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: theme.primaryColor.withValues(alpha: 0.4),
                              blurRadius: 22,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              _monthName(now.month),
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${now.day}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 38,
                                fontWeight: FontWeight.w800,
                                height: 1.05,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'DAILY MIX',
                              style: TextStyle(
                                color: theme.highlightColor
                                    .withValues(alpha: 0.85),
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.4,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              S.dailySongsTitle,
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 26,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.4,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              S.dailyGeneratedHint,
                              style: TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                PrimaryPillButton(
                                  icon: Icons.play_arrow_rounded,
                                  label: S.playAll,
                                  color: theme.primaryColor,
                                  onPressed: _songs.isEmpty
                                      ? null
                                      : () => player.playSong(
                                            _songs[0],
                                            newQueue: _songs,
                                            index: 0,
                                          ),
                                ),
                                const SizedBox(width: 12),
                                SecondaryPillButton(
                                  icon: Icons.shuffle_rounded,
                                  label: S.shufflePlay,
                                  onPressed: _songs.isEmpty
                                      ? null
                                      : () {
                                          final shuffled =
                                              List<Song>.from(_songs)..shuffle();
                                          player.playSong(
                                            shuffled[0],
                                            newQueue: shuffled,
                                            index: 0,
                                          );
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
                const SizedBox(height: 22),
                if (_songs.isNotEmpty)
                  SongListHeader(showCover: true, showAlbum: true),
              ],
            ),
          ),
        ),
        if (_songs.isEmpty)
          SliverToBoxAdapter(
            child: ContentStateView(
              icon: Icons.person_outline_rounded,
              title: S.noDailySongs,
              subtitle: S.dailyEmptyHint,
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(32, 0, 32, 120),
            sliver: SliverList.builder(
              itemCount: _songs.length,
              itemBuilder: (ctx, index) => SongRow(
                index: index,
                song: _songs[index],
                queue: _songs,
                showAlbum: true,
                showCover: true,
              ),
            ),
          ),
      ],
    );
  }

  String _monthName(int month) => S.monthName(month);
}
