import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import 'models/app_theme.dart';
import 'models/music.dart';
import 'providers/player_provider.dart';
import 'providers/theme_provider.dart';
import 'services/rust_core_service.dart';

import 'components/night_bokeh_background.dart';
import 'components/title_bar.dart';
import 'components/sidebar.dart';
import 'components/player_bar.dart';
import 'components/lyrics_overlay.dart';
import 'components/queue_drawer.dart';

import 'views/home_view.dart';
import 'views/daily_recommend_view.dart';
import 'views/playlist_square_view.dart';
import 'views/browse_view.dart';
import 'views/radio_view.dart';
import 'views/search_view.dart';
import 'views/playlist_detail_view.dart';
import 'views/album_detail_view.dart';
import 'views/artist_detail_view.dart';
import 'views/history_view.dart';
import 'views/favorites_view.dart';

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

  // Limit in-memory image cache to avoid memory bloat
  PaintingBinding.instance.imageCache.maximumSizeBytes = 128 * 1024 * 1024;
  PaintingBinding.instance.imageCache.maximumSize = 300;

  // Desktop window configuration
  if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
    await windowManager.ensureInitialized();

    const windowOptions = WindowOptions(
      size: Size(1220, 800),
      minimumSize: Size(1000, 660),
      center: true,
      backgroundColor: Colors.transparent,
      skipTaskbar: false,
      titleBarStyle: TitleBarStyle.hidden,
      title: 'glMusic',
    );

    windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }

  // Initialize Rust backend service and wait until ready
  await RustCoreService().init();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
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
    final theme = context.watch<ThemeProvider>();

    return MaterialApp(
      title: 'glMusic',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: AppColors.canvas,
        primaryColor: theme.primaryColor,
        colorScheme: ColorScheme.dark(
          primary: theme.primaryColor,
          secondary: theme.secondaryColor,
          surface: AppColors.surface,
        ),
        fontFamily: Platform.isWindows ? 'Microsoft YaHei' : 'PingFang SC',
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
      home: const MainShell(),
    );
  }
}

class MainShell extends StatelessWidget {
  const MainShell({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();

    return CallbackShortcuts(
      bindings: {
        // Space -> Toggle Play / Pause
        const SingleActivator(LogicalKeyboardKey.space): () {
          final focus = FocusManager.instance.primaryFocus;
          if (focus == null || focus.context?.widget is! EditableText) {
            player.togglePlayPause();
          }
        },
        // Cmd/Ctrl + K -> Jump to Search
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () {
          player.navigateTo('search');
        },
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () {
          player.navigateTo('search');
        },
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
              // 1. Ambient Obsidian Studio Mesh Background
              const Positioned.fill(
                child: RepaintBoundary(
                  child: NightBokehBackground(),
                ),
              ),

              // 2. Native Full-Height Split View Layout
              Row(
                children: [
                  // Full-Height Translucent Sidebar
                  const Sidebar(),

                  // Right Main Pane (Glass Header + Scroll Content + Floating Dock)
                  Expanded(
                    child: Column(
                      children: [
                        // Seamless Window Drag Header with Quick Search
                        const TitleBar(),

                        // Main Canvas + Floating Player Bar + Queue Popover
                        Expanded(
                          child: Stack(
                            children: [
                              // View Switcher
                              Positioned.fill(
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 220),
                                  switchInCurve: Curves.easeOutCubic,
                                  switchOutCurve: Curves.easeInCubic,
                                  child: KeyedSubtree(
                                    key: ValueKey(
                                      '${player.currentNav.route}_${player.currentNav.id ?? 0}_${player.currentNav.meta is String ? player.currentNav.meta : ""}',
                                    ),
                                    child: _resolveView(player.currentNav),
                                  ),
                                ),
                              ),

                              // Subtle bottom atmospheric scrim so scrolling content melts cleanly behind the dock
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                height: 108,
                                child: IgnorePointer(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          AppColors.canvas.withValues(alpha: 0.0),
                                          AppColors.canvas.withValues(alpha: 0.65),
                                          AppColors.canvas.withValues(alpha: 0.92),
                                        ],
                                        stops: const [0.0, 0.55, 1.0],
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                              // Liquid Glass Floating Player Console
                              const Align(
                                alignment: Alignment.bottomCenter,
                                child: PlayerBar(),
                              ),

                              // Queue Drawer Popover
                              const QueueDrawer(),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              // 3. Fullscreen Immersive Lyrics Overlay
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
      case 'favorites':
        return const FavoritesView();
      default:
        return const HomeView();
    }
  }
}
