import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/app_theme.dart';
import '../models/music.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';
import '../services/rust_core_service.dart';
import '../components/song_row.dart';

class DailyRecommendView extends StatefulWidget {
  const DailyRecommendView({super.key});

  @override
  State<DailyRecommendView> createState() => _DailyRecommendViewState();
}

class _DailyRecommendViewState extends State<DailyRecommendView> {
  final RustCoreService _core = RustCoreService();
  List<Song> _songs = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadDailySongs();
  }

  Future<void> _loadDailySongs() async {
    setState(() => _isLoading = true);
    try {
      final songs = await _core.getDailyRecommendSongs();
      if (mounted) {
        setState(() {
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
    final player = context.watch<PlayerProvider>();
    final theme = context.watch<ThemeProvider>();
    final now = DateTime.now();

    if (_isLoading) {
      return Center(
        child: CircularProgressIndicator(
          strokeWidth: 2.2,
          valueColor: AlwaysStoppedAnimation<Color>(theme.primaryColor),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 20, 32, 120),
      children: [
        // Editorial Daily Mix Hero Card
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
            border: Border.all(color: AppColors.borderSubtle, width: 0.8),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Calendar Date Emblem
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
                        color: theme.highlightColor.withValues(alpha: 0.8),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.4,
                      ),
                    ),
                    const SizedBox(height: 5),
                    const Text(
                      '每日歌曲推荐',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 5),
                    const Text(
                      '根据你的音乐口味生成 · 每天 06:00 更新',
                      style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                    ),
                    const SizedBox(height: 16),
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

        const SizedBox(height: 24),

        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              SizedBox(width: 34, child: Text('#', style: TextStyle(color: AppColors.textSubtle, fontSize: 11.5))),
              SizedBox(width: 58),
              Expanded(flex: 5, child: Text('歌曲', style: TextStyle(color: AppColors.textSubtle, fontSize: 11.5))),
              Expanded(flex: 3, child: Text('歌手', style: TextStyle(color: AppColors.textSubtle, fontSize: 11.5))),
              Expanded(flex: 4, child: Text('专辑', style: TextStyle(color: AppColors.textSubtle, fontSize: 11.5))),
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
              showAlbum: true,
              showCover: true,
            );
          },
        ),
      ],
    );
  }

  String _monthName(int month) {
    const names = ['一月', '二月', '三月', '四月', '五月', '六月', '七月', '八月', '九月', '十月', '十一月', '十二月'];
    return names[(month - 1).clamp(0, 11)];
  }
}
