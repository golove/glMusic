import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../components/hover_play_card.dart';
import '../components/shared_ui.dart';
import '../models/app_theme.dart';
import '../models/music.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';
import '../services/rust_core_service.dart';
import '../l10n/app_strings.dart';
import '../providers/language_provider.dart';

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
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _loadPlaylists();
  }

  Future<void> _loadPlaylists() async {
    final cached =
        _core.cache.getSync<List<Playlist>>('top_pl_${_currentCategory}_35_0');
    if (cached != null) {
      setState(() {
        _playlists = cached;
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
      final list = await _core.getTopPlaylists(cat: _currentCategory, limit: 35);
      if (mounted) {
        setState(() {
          _playlists = list;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _hasError = _playlists.isEmpty;
        });
      }
    }
  }

  void _onCategorySelected(String cat) {
    if (_currentCategory == cat) return;
    setState(() => _currentCategory = cat);
    _loadPlaylists();
  }

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final accent = context.select<ThemeProvider, Color>((t) => t.primaryColor);
    final player = context.read<PlayerProvider>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 2, 32, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                S.playlistSquare,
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
                                ? accent
                                : Colors.white.withValues(alpha: 0.055),
                            borderRadius: BorderRadius.circular(17),
                          ),
                          child: Text(
                            S.playlistCategoryLabel(cat),
                            style: TextStyle(
                              color: isSelected
                                  ? Colors.white
                                  : AppColors.textSecondary,
                              fontSize: 12.5,
                              fontWeight: isSelected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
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
        Expanded(
          child: _isLoading
              ? const Padding(
                  padding: EdgeInsets.fromLTRB(32, 12, 32, 0),
                  child: PlaylistGridSkeleton(itemCount: 10),
                )
              : _hasError
                  ? ContentStateView(
                      icon: Icons.grid_view_rounded,
                      title: S.playlistSquareLoadFailed,
                      actionLabel: S.retry,
                      onAction: _loadPlaylists,
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final crossAxisCount =
                            (constraints.maxWidth / 172).floor().clamp(4, 6);

                        return GridView.builder(
                          padding: const EdgeInsets.fromLTRB(32, 12, 32, 120),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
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
                              onTap: () => player.navigateTo(
                                'playlistDetail',
                                id: pl.id,
                                title: pl.name,
                                meta: pl,
                              ),
                              onPlay: () async {
                                try {
                                  final (_, songs) =
                                      await _core.getPlaylistDetail(pl.id);
                                  if (songs.isNotEmpty) {
                                    player.playSong(
                                      songs[0],
                                      newQueue: songs,
                                      index: 0,
                                    );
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
