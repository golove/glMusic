import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/app_theme.dart';
import '../providers/player_provider.dart';
import '../components/song_row.dart';

class HistoryView extends StatelessWidget {
  const HistoryView({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final songs = player.history;

    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 20, 32, 120),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '播放历史',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '最近聆听过的 ${songs.length} 首音乐',
                  style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
                ),
              ],
            ),
            const Spacer(),
            if (songs.isNotEmpty)
              OutlinedButton.icon(
                icon: const Icon(Icons.delete_outline_rounded, size: 16),
                label: const Text('清空历史', style: TextStyle(fontSize: 12.5)),
                style: OutlinedButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.045),
                  foregroundColor: AppColors.textSecondary,
                  side: const BorderSide(color: AppColors.borderLight, width: 0.8),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                ),
                onPressed: () => player.clearHistory(),
              ),
          ],
        ),

        const SizedBox(height: 22),

        if (songs.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 90),
            child: Center(
              child: Column(
                children: [
                  Icon(Icons.history_rounded, size: 40, color: Colors.white24),
                  SizedBox(height: 12),
                  Text(
                    '暂无播放历史，去发现几首好歌吧',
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
