import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import 'models/app_theme.dart';
import 'models/music.dart';
import 'providers/custom_playlist_provider.dart';
import 'providers/download_provider.dart';
import 'providers/source_settings_provider.dart';
import 'providers/language_provider.dart';
import 'providers/lyrics_style_provider.dart';
import 'providers/player_provider.dart';
import 'providers/sleep_timer_provider.dart';
import 'providers/theme_provider.dart';
import 'services/rust_core_service.dart';

import 'components/lyrics_overlay.dart';
import 'components/night_bokeh_background.dart';
import 'components/player_bar.dart';
import 'components/queue_drawer.dart';
import 'components/sidebar.dart';

import 'views/album_detail_view.dart';
import 'views/artist_detail_view.dart';
import 'views/browse_view.dart';
import 'views/custom_playlist_detail_view.dart';
import 'views/downloads_view.dart';
import 'views/source_settings_view.dart';
import 'views/library_views.dart';
import 'views/daily_recommend_view.dart';
import 'views/favorites_view.dart';
import 'views/history_view.dart';
import 'views/home_view.dart';
import 'views/personal_fm_view.dart';
import 'views/playlist_detail_view.dart';
import 'views/playlist_square_view.dart';
import 'views/radio_view.dart';
import 'views/search_view.dart';

class AppHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    client.userAgent =
        'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36';
    return client;
  }
}

void main() async {
  HttpOverrides.global = AppHttpOverrides();
  WidgetsFlutterBinding.ensureInitialized();

  PaintingBinding.instance.imageCache.maximumSizeBytes = 64 * 1024 * 1024;
  PaintingBinding.instance.imageCache.maximumSize = 150;

  if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
    await windowManager.ensureInitialized();

    const windowOptions = WindowOptions(
      size: Size(1220, 800),
      minimumSize: Size(1000, 660),
      center: true,
      backgroundColor: Color(0xFF161616),
      skipTaskbar: false,
      titleBarStyle: TitleBarStyle.hidden,
      title: 'glMusic',
    );

    windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }

  // Never block first frame on the Rust core: if it is slow to start
  // (port busy, binary missing, ping hanging) the window would show
  // blank/unresponsive. Give it a short head start, then run the app
  // anyway; init keeps going in the background and API errors are
  // not cached, so views recover once the core is up.
  // 启动即初始化音源配置（与 Mac 版 glMusicApp 一致）
  final sourceSettings = SourceSettingsProvider();

  try {
    await RustCoreService()
        .init()
        .timeout(const Duration(seconds: 4));
  } catch (_) {
    // Core still starting in background; do not block UI.
  }

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => LyricsStyleProvider()),
        ChangeNotifierProvider(create: (_) => CustomPlaylistProvider()),
        ChangeNotifierProvider(create: (_) => DownloadProvider()),
        ChangeNotifierProvider.value(value: sourceSettings),
        ChangeNotifierProvider(create: (_) => SleepTimerProvider()),
        ChangeNotifierProvider(create: (_) => PlayerProvider()),
      ],
      child: const GLMusicApp(),
    ),
  );
}

class GLMusicApp extends StatelessWidget {
  const GLMusicApp({super.key});

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final theme = context.watch<ThemeProvider>();

    return MaterialApp(
      title: 'glMusic',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: theme.isLight ? Brightness.light : Brightness.dark,
        scaffoldBackgroundColor: AppColors.canvas,
        primaryColor: theme.primaryColor,
        colorScheme: theme.isLight
            ? ColorScheme.light(
                primary: theme.primaryColor,
                secondary: theme.secondaryColor,
                surface: AppColors.surface,
              )
            : ColorScheme.dark(
                primary: theme.primaryColor,
                secondary: theme.secondaryColor,
                surface: AppColors.surface,
              ),
        // Per-platform CJK fonts with fallbacks so Windows/Linux render
        // Chinese consistently instead of falling back to a default face.
        fontFamily: Platform.isWindows
            ? 'Microsoft YaHei UI'
            : Platform.isLinux
                ? 'Noto Sans CJK SC'
                : 'PingFang SC',
        fontFamilyFallback: const [
          'PingFang SC',
          'Microsoft YaHei UI',
          'Microsoft YaHei',
          'Noto Sans CJK SC',
          'Noto Sans SC',
          'WenQuanYi Micro Hei',
        ],
        useMaterial3: true,
        splashColor: Colors.white.withValues(alpha: 0.05),
        highlightColor: Colors.white.withValues(alpha: 0.04),
        hoverColor: Colors.white.withValues(alpha: 0.04),
        scrollbarTheme: ScrollbarThemeData(
          thumbColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.dragged)) {
              return Colors.white.withValues(alpha: 0.28);
            }
            return Colors.white.withValues(alpha: 0.12);
          }),
          radius: const Radius.circular(8),
          thickness: WidgetStateProperty.all(5),
        ),
      ),
      // macOS accessibility bridge (AXTree) crashes this app when the
      // semantics tree churns (menu/dialog pops, window resize). The app
      // does not rely on VoiceOver, so exclude semantics entirely.
      builder: (context, child) => ExcludeSemantics(child: child!),
      home: const MainShell(),
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final player = context.read<PlayerProvider>();
      final sleepTimer = context.read<SleepTimerProvider>();
      final style = context.read<LyricsStyleProvider>();
      player.onTrackNaturalComplete = sleepTimer.handleSongCompleted;
      player.updateLyricOffsetMs(style.lyricOffsetMs);
    });
  }

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    // Watch light/dark so the whole shell rebuilds and every AppColors
    // token re-reads on toggle (many widgets only select accent colour).
    context.select<ThemeProvider, bool>((t) => t.isLight);
    final currentNav =
        context.select<PlayerProvider, NavDestination>((p) => p.currentNav);
    final player = context.read<PlayerProvider>();
    final canGoBack = context.select<PlayerProvider, bool>((p) => p.canGoBack);
    final accent = context.select<ThemeProvider, Color>((t) => t.primaryColor);

    return CallbackShortcuts(
      bindings: {
        // Space -> Toggle Play / Pause (only when not editing text)
        const SingleActivator(LogicalKeyboardKey.space): () {
          final focus = FocusManager.instance.primaryFocus;
          if (focus == null || focus.context?.widget is! EditableText) {
            player.togglePlayPause();
          }
        },
        // Cmd/Ctrl + K -> Search
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () {
          player.navigateTo('search');
        },
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () {
          player.navigateTo('search');
        },
        // Cmd/Ctrl + [ -> Navigate Back
        const SingleActivator(LogicalKeyboardKey.bracketLeft, control: true):
            player.navigateBack,
        const SingleActivator(LogicalKeyboardKey.bracketLeft, meta: true):
            player.navigateBack,
        // Cmd/Ctrl + Right -> Next Track
        const SingleActivator(LogicalKeyboardKey.arrowRight, control: true):
            player.next,
        const SingleActivator(LogicalKeyboardKey.arrowRight, meta: true):
            player.next,
        // Cmd/Ctrl + Left -> Prev Track
        const SingleActivator(LogicalKeyboardKey.arrowLeft, control: true):
            player.previous,
        const SingleActivator(LogicalKeyboardKey.arrowLeft, meta: true):
            player.previous,
        // Cmd/Ctrl + Up -> Volume Up
        const SingleActivator(LogicalKeyboardKey.arrowUp, control: true): () {
          player.setVolume((player.volume + 0.05).clamp(0.0, 1.0));
        },
        const SingleActivator(LogicalKeyboardKey.arrowUp, meta: true): () {
          player.setVolume((player.volume + 0.05).clamp(0.0, 1.0));
        },
        // Cmd/Ctrl + Down -> Volume Down
        const SingleActivator(LogicalKeyboardKey.arrowDown, control: true): () {
          player.setVolume((player.volume - 0.05).clamp(0.0, 1.0));
        },
        const SingleActivator(LogicalKeyboardKey.arrowDown, meta: true): () {
          player.setVolume((player.volume - 0.05).clamp(0.0, 1.0));
        },
        // Cmd/Ctrl + L -> Toggle Lyrics
        const SingleActivator(LogicalKeyboardKey.keyL, control: true):
            player.toggleLyrics,
        const SingleActivator(LogicalKeyboardKey.keyL, meta: true):
            player.toggleLyrics,
        // Esc -> Close lyrics or queue
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (player.isShowingLyrics) {
            player.toggleLyrics(false);
          } else if (player.isShowingQueue) {
            player.toggleQueue(false);
          }
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: Stack(
            children: [
              // 1. Static Luminous 8-Spot Night Bokeh Backdrop (0% idle CPU/GPU)
              const Positioned.fill(
                child: RepaintBoundary(
                  child: NightBokehBackground(),
                ),
              ),

              // 2. Content extends under the frosted sidebar (native
              // pass-through): sidebar floats above, cards sliding left
              // blur underneath it, including the bottom footer zone.
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 208),
                      child: Column(
                      children: [
                        // No title bar: slim invisible drag strip.
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onPanStart: (_) =>
                              windowManager.startDragging(),
                          child: const SizedBox(height: 20),
                        ),
                        Expanded(
                          child: Stack(
                            fit: StackFit.expand,
                            clipBehavior: Clip.none,
                            children: [
                              Positioned.fill(
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 300),
                                  switchInCurve: Curves.easeOutCubic,
                                  switchOutCurve: Curves.easeInCubic,
                                  child: KeyedSubtree(
                                    key: ValueKey(
                                      '${currentNav.route}_${currentNav.id ?? 0}_${currentNav.meta is String ? currentNav.meta : ""}',
                                    ),
                                    child: _resolveView(currentNav),
                                  ),
                                ),
                              ),

                              // Subtle bottom atmospheric scrim behind floating capsule
                              AnimatedPositioned(
                                duration: const Duration(milliseconds: 380),
                                curve: currentNav.route == 'personalFm'
                                    ? Curves.easeInCubic
                                    : Curves.easeOutCubic,
                                left: 0,
                                right: 0,
                                bottom: currentNav.route == 'personalFm'
                                    ? -96
                                    : 0,
                                height: 96,
                                child: IgnorePointer(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          AppColors.canvas.withValues(alpha: 0.0),
                                          AppColors.canvas
                                              .withValues(alpha: 0.62),
                                          AppColors.canvas
                                              .withValues(alpha: 0.90),
                                        ],
                                        stops: const [0.0, 0.55, 1.0],
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                              Align(
                                alignment: Alignment.bottomCenter,
                                child: AnimatedSlide(
                                  duration:
                                      const Duration(milliseconds: 380),
                                  curve: currentNav.route == 'personalFm'
                                      ? Curves.easeInCubic
                                      : Curves.easeOutCubic,
                                  offset: currentNav.route == 'personalFm'
                                      ? const Offset(0, 1.6)
                                      : Offset.zero,
                                  child: AnimatedOpacity(
                                    duration:
                                        const Duration(milliseconds: 380),
                                    opacity: currentNav.route == 'personalFm'
                                        ? 0
                                        : 1,
                                    child: IgnorePointer(
                                      ignoring:
                                          currentNav.route == 'personalFm',
                                      child: const PlayerBar(),
                                    ),
                                  ),
                                ),
                              ),

                              const QueueDrawer(),
                            ],
                          ),
                        ),
                      ],
                      ),
                    ),
                  ),
                  const Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: 208,
                    child: Sidebar(),
                  ),
                  // Circular back button floating at the content's
                  // top-left corner, left of the detail cover
                  // (native position).
                  if (canGoBack)
                    Positioned(
                      left: 205,
                      top: 22,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: player.navigateBack,
                          child: Container(
                            width: 30,
                            height: 30,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.transparent,
                            ),
                            child: Icon(
                              Icons.chevron_left_rounded,
                              size: 20,
                              color: accent,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),

              // 3. Fullscreen Immersive Fluid Aura Lyrics Theater
              const LyricsOverlay(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _resolveView(NavDestination nav) {
    switch (nav.route) {
      case 'home':
        return const HomeView();
      case 'daily':
        return const DailyRecommendView();
      case 'personalFm':
        return const PersonalFmView();
      case 'playlistSquare':
        return const PlaylistSquareView();
      case 'browse':
        return const BrowseView();
      case 'radio':
        return const RadioView();
      case 'search':
        return SearchView(
          initialQuery: nav.meta is String ? nav.meta as String : null,
        );
      case 'playlistDetail':
        return PlaylistDetailView(
          playlistId: nav.id ?? 0,
          initialPlaylist: nav.meta is Playlist ? nav.meta as Playlist : null,
        );
      case 'customPlaylistDetail':
        return CustomPlaylistDetailView(
          playlistId: nav.meta is String ? nav.meta as String : '',
        );
      case 'albumDetail':
        return AlbumDetailView(
          albumId: nav.id ?? 0,
          initialAlbum: nav.meta is Album ? nav.meta as Album : null,
        );
      case 'artistDetail':
        return ArtistDetailView(
          artistId: nav.id ?? 0,
          initialArtist: nav.meta is Artist ? nav.meta as Artist : null,
        );
      case 'history':
        return const HistoryView();
      case 'artists':
        return const ArtistsView();
      case 'albums':
        return const AlbumsView();
      case 'downloads':
        return const DownloadsView();
      case 'sourceSettings':
        return const SourceSettingsView();
      case 'favorites':
        return const FavoritesView();
      default:
        return const HomeView();
    }
  }
}
