import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/app_theme.dart';
import '../models/music.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';
import '../services/rust_core_service.dart';
import '../components/hover_play_card.dart';

class RadioView extends StatefulWidget {
  const RadioView({super.key});

  @override
  State<RadioView> createState() => _RadioViewState();
}

class _RadioViewState extends State<RadioView> {
  final RustCoreService _core = RustCoreService();
  List<BannerItem> _banners = [];
  List<Playlist> _radios = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadRadio();
  }

  Future<void> _loadRadio() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        _core.getDjBanners(),
        _core.getDjRecommend(),
      ]);

      if (mounted) {
        setState(() {
          _banners = results[0] as List<BannerItem>;
          _radios = results[1] as List<Playlist>;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    final player = context.read<PlayerProvider>();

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
        const Text(
          '广播电台',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 28,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          '播客、声景与精选声音频道',
          style: TextStyle(color: AppColors.textMuted, fontSize: 13),
        ),
        const SizedBox(height: 22),

        if (_banners.isNotEmpty) ...[
          SizedBox(
            height: 164,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _banners.length,
              separatorBuilder: (_, _) => const SizedBox(width: 16),
              itemBuilder: (ctx, index) {
                final b = _banners[index];
                return Container(
                  width: 390,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.borderSubtle, width: 0.8),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CachedNetworkImage(imageUrl: b.imageUrl, fit: BoxFit.cover),
                        Positioned(
                          right: 10,
                          bottom: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: theme.primaryColor,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              b.typeTitle,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 30),
        ],

        const Text(
          '精选推荐电台',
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
              itemCount: _radios.length,
              itemBuilder: (ctx, index) {
                final radio = _radios[index];
                return HoverPlayCard(
                  title: radio.name,
                  subtitle: radio.description,
                  imageUrl: radio.coverImgUrl,
                  playCount: radio.playCount,
                  onTap: () => player.navigateTo('playlistDetail', id: radio.id, meta: radio),
                  onPlay: () => player.navigateTo('playlistDetail', id: radio.id, meta: radio),
                );
              },
            );
          },
        ),
      ],
    );
  }
}
