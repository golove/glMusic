import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/app_theme.dart';
import '../models/music.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';
import '../services/rust_core_service.dart';
import '../components/hover_play_card.dart';

class PlaylistSquareView extends StatefulWidget {
  const PlaylistSquareView({super.key});

  @override
  State<PlaylistSquareView> createState() => _PlaylistSquareViewState();
}

class _PlaylistSquareViewState extends State<PlaylistSquareView> {
  final RustCoreService _core = RustCoreService();

  static const List<String> _categories = [
    '全部',
    '华语',
    '流行',
    '摇滚',
    '民谣',
    '电子',
    '轻音乐',
    'ACG',
    '欧美',
    '说唱',
  ];

  String _currentCategory = '全部';
  List<Playlist> _playlists = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadPlaylists();
  }

  Future<void> _loadPlaylists() async {
    setState(() => _isLoading = true);
    try {
      final list = await _core.getTopPlaylists(cat: _currentCategory, limit: 35);
      if (mounted) {
        setState(() {
          _playlists = list;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _onCategorySelected(String cat) {
    if (_currentCategory == cat) return;
    setState(() => _currentCategory = cat);
    _loadPlaylists();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    final player = context.read<PlayerProvider>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Editorial Header + Clean Filled Category Pills
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 20, 32, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '歌单广场',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 34,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _categories.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (ctx, index) {
                    final cat = _categories[index];
                    final isSelected = cat == _currentCategory;

                    return MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: () => _onCategorySelected(cat),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(horizontal: 15),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: isSelected
                                ? theme.primaryColor
                                : Colors.white.withValues(alpha: 0.055),
                            borderRadius: BorderRadius.circular(17),
                          ),
                          child: Text(
                            cat,
                            style: TextStyle(
                              color: isSelected ? Colors.white : AppColors.textSecondary,
                              fontSize: 12.5,
                              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),

        // Grid Content
        Expanded(
          child: _isLoading
              ? Center(
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    valueColor: AlwaysStoppedAnimation<Color>(theme.primaryColor),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final crossAxisCount = (constraints.maxWidth / 172).floor().clamp(4, 6);

                    return GridView.builder(
                      padding: const EdgeInsets.fromLTRB(32, 12, 32, 120),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: crossAxisCount,
                        crossAxisSpacing: 20,
                        mainAxisSpacing: 24,
                        childAspectRatio: 0.76,
                      ),
                      itemCount: _playlists.length,
                      itemBuilder: (ctx, index) {
                        final pl = _playlists[index];
                        return HoverPlayCard(
                          title: pl.name,
                          imageUrl: pl.coverImgUrl,
                          playCount: pl.playCount,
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
        ),
      ],
    );
  }
}
