import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/app_theme.dart';
import '../models/music.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';
import '../services/rust_core_service.dart';
import '../components/hover_play_card.dart';

class BrowseView extends StatefulWidget {
  const BrowseView({super.key});

  @override
  State<BrowseView> createState() => _BrowseViewState();
}

class _BrowseViewState extends State<BrowseView> {
  final RustCoreService _core = RustCoreService();
  List<Playlist> _toplists = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadToplists();
  }

  Future<void> _loadToplists() async {
    setState(() => _isLoading = true);
    try {
      final list = await _core.getToplists();
      if (mounted) {
        setState(() {
          _toplists = list;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerProvider>();
    final theme = context.watch<ThemeProvider>();

    if (_isLoading) {
      return Center(
        child: CircularProgressIndicator(
          strokeWidth: 2.2,
          valueColor: AlwaysStoppedAnimation<Color>(theme.primaryColor),
        ),
      );
    }

    final officialCharts = _toplists.take(4).toList();
    final globalCharts = _toplists.skip(4).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 20, 32, 120),
      children: [
        const Text(
          '排行榜',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 28,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          '实时追踪全网最热音乐趋势',
          style: TextStyle(color: AppColors.textMuted, fontSize: 13),
        ),
        const SizedBox(height: 24),

        const Text(
          '官方权威榜',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 16),

        LayoutBuilder(
          builder: (context, constraints) {
            final crossAxisCount = constraints.maxWidth > 760 ? 4 : 2;

            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: crossAxisCount,
                crossAxisSpacing: 20,
                mainAxisSpacing: 22,
                childAspectRatio: 0.78,
              ),
              itemCount: officialCharts.length,
              itemBuilder: (ctx, index) {
                final pl = officialCharts[index];
                return HoverPlayCard(
                  title: pl.name,
                  subtitle: pl.description,
                  imageUrl: pl.coverImgUrl,
                  onTap: () => player.navigateTo('playlistDetail', id: pl.id, meta: pl),
                  onPlay: () async {
                    try {
                      final (_, songs) = await _core.getPlaylistDetail(pl.id);
                      if (songs.isNotEmpty) {
                        player.playSong(songs[0], newQueue: songs, index: 0);
                      }
                    } catch (_) {}
                  },
                );
              },
            );
          },
        ),

        const SizedBox(height: 36),

        const Text(
          '全球媒体榜',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 16),

        LayoutBuilder(
          builder: (context, constraints) {
            final crossAxisCount = (constraints.maxWidth / 172).floor().clamp(4, 6);

            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: crossAxisCount,
                crossAxisSpacing: 20,
                mainAxisSpacing: 24,
                childAspectRatio: 0.76,
              ),
              itemCount: globalCharts.length,
              itemBuilder: (ctx, index) {
                final pl = globalCharts[index];
                return HoverPlayCard(
                  title: pl.name,
                  imageUrl: pl.coverImgUrl,
                  onTap: () => player.navigateTo('playlistDetail', id: pl.id, meta: pl),
                  onPlay: () async {
                    try {
                      final (_, songs) = await _core.getPlaylistDetail(pl.id);
                      if (songs.isNotEmpty) {
                        player.playSong(songs[0], newQueue: songs, index: 0);
                      }
                    } catch (_) {}
                  },
                );
              },
            );
          },
        ),
      ],
    );
  }
}
