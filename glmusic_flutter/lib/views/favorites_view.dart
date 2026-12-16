import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/app_theme.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';
import '../components/song_row.dart';

class FavoritesView extends StatelessWidget {
  const FavoritesView({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final theme = context.watch<ThemeProvider>();
    final songs = player.favorites;

    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 20, 32, 120),
      children: [
        // Editorial Favorites Hero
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
            border: Border.all(color: AppColors.borderSubtle, width: 0.8),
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
                child: const Icon(Icons.favorite_rounded, color: Colors.white, size: 34),
              ),
              const SizedBox(width: 22),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'LIBRARY',
                    style: TextStyle(
                      color: theme.highlightColor.withValues(alpha: 0.8),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.4,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    '喜欢音乐',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '共收藏 ${songs.length} 首曲目',
                    style: const TextStyle(color: AppColors.textMuted, fontSize: 12.5),
                  ),
                ],
              ),
              const Spacer(),
              if (songs.isNotEmpty)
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
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                    elevation: 0,
                  ),
                  onPressed: () => player.playSong(songs[0], newQueue: songs, index: 0),
                ),
            ],
          ),
        ),

        const SizedBox(height: 24),

        if (songs.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 90),
            child: Center(
              child: Column(
                children: [
                  Icon(Icons.favorite_border_rounded, size: 40, color: Colors.white24),
                  SizedBox(height: 12),
                  Text(
                    '暂无喜欢音乐，点击歌曲右侧的爱心即可收藏',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 13.5),
                  ),
                ],
              ),
            ),
          )
        else ...[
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
            itemCount: songs.length,
            itemBuilder: (ctx, index) {
              return SongRow(
                index: index,
                song: songs[index],
                queue: songs,
                showAlbum: true,
                showCover: true,
              );
            },
          ),
        ],
      ],
    );
  }
}
