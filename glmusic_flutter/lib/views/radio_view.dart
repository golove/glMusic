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
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _loadRadio();
  }

  Future<void> _loadRadio() async {
    final cachedBanners = _core.cache.getSync<List<BannerItem>>('dj_banners');
    final cachedRadios = _core.cache.getSync<List<Playlist>>('dj_recommend');
    if (cachedBanners != null && cachedRadios != null) {
      setState(() {
        _banners = cachedBanners;
        _radios = cachedRadios;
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
      if (mounted) {
        setState(() {
          _isLoading = false;
          _hasError = _radios.isEmpty && _banners.isEmpty;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final accent = context.select<ThemeProvider, Color>((t) => t.primaryColor);
    final player = context.read<PlayerProvider>();

    if (_isLoading) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(32, 2, 32, 0),
        child: Column(
          children: [
            ShimmerBox(height: 164, borderRadius: 16),
            SizedBox(height: 28),
            PlaylistGridSkeleton(itemCount: 10),
          ],
        ),
      );
    }

    if (_hasError) {
      return ContentStateView(
        icon: Icons.podcasts_rounded,
        title: S.radioLoadFailed,
        actionLabel: S.retry,
        onAction: _loadRadio,
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 2, 32, 120),
      children: [
        Text(
          S.radio,
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 28,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          S.radioSubtitle,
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
                        CoverImage(
                          url: b.imageUrl,
                          size: 390,
                          height: 164,
                          borderRadius: 16,
                          showBorder: false,
                        ),
                        Positioned(
                          right: 10,
                          bottom: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: accent,
                              borderRadius: BorderRadius.circular(99),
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
        Text(
          S.featuredRadio,
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final crossAxisCount =
                (constraints.maxWidth / 172).floor().clamp(4, 6);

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
                  onTap: () => player.navigateTo(
                    'playlistDetail',
                    id: radio.id,
                    title: radio.name,
                    meta: radio,
                  ),
                  onPlay: () => player.navigateTo(
                    'playlistDetail',
                    id: radio.id,
                    title: radio.name,
                    meta: radio,
                  ),
                );
              },
            );
          },
        ),
      ],
    );
  }
}
