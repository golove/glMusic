//
//  ContentView.swift
//  glMusic-ios
//
//  Created by go love on 12/8/26.
//

import Observation
import SwiftData
import SwiftUI

enum AppTab: Hashable {
    case discover
    case library
    case search
}

enum AppRoute: Hashable {
    case playlist(id: Int, title: String, coverURL: URL?)
    case album(id: Int, title: String, coverURL: URL?)
    case artist(id: Int, name: String, avatarURL: URL?)
}

@MainActor
@Observable
final class AppRouter {
    var selectedTab: AppTab = .discover
    var discoverPath = NavigationPath()
    var libraryPath = NavigationPath()
    var searchPath = NavigationPath()

    func push(_ route: AppRoute) {
        switch selectedTab {
        case .discover:
            discoverPath.append(route)
        case .library:
            libraryPath.append(route)
        case .search:
            searchPath.append(route)
        }
    }
}

struct AppRouteDestinationModifier: ViewModifier {
    func body(content: Content) -> some View {
        content.navigationDestination(for: AppRoute.self) { route in
            switch route {
            case let .playlist(id, title, coverURL):
                PlaylistDetailView(playlistId: id, initialTitle: title, initialCoverURL: coverURL)
            case let .album(id, title, coverURL):
                AlbumDetailView(albumId: id, initialTitle: title, initialCoverURL: coverURL)
            case let .artist(id, name, avatarURL):
                ArtistDetailView(artistId: id, initialName: name, initialAvatarURL: avatarURL)
            }
        }
    }
}

extension View {
    func withAppRouteDestinations() -> some View {
        modifier(AppRouteDestinationModifier())
    }
}

struct ThemedRootContainer<Content: View>: View {
    @Environment(\.colorScheme) private var systemColorScheme
    @Environment(ThemeManager.self) private var themeManager
    @ViewBuilder let content: () -> Content

    var body: some View {
        let effectiveScheme = themeManager.appearanceMode.colorScheme ?? systemColorScheme
        content()
            .tint(themeManager.accentColor(for: effectiveScheme))
            .preferredColorScheme(themeManager.appearanceMode.colorScheme)
    }
}

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(NCMService.self) private var ncmService
    @Environment(AudioPlayerManager.self) private var audioPlayer
    @Environment(ThemeManager.self) private var themeManager
    @Environment(SongDownloadManager.self) private var downloadManager

    @State private var router = AppRouter()
    @State private var showNowPlaying = false
    @State private var showQueueSheet = false

    var body: some View {
        TabView(selection: $router.selectedTab) {
            Tab("发现", systemImage: "safari", value: AppTab.discover) {
                DiscoverMusicView()
            }

            Tab("音乐库", systemImage: "books.vertical", value: AppTab.library) {
                LibraryView()
            }

            Tab("搜索", systemImage: "magnifyingglass", value: AppTab.search) {
                SearchView()
            }
        }
        .tabViewBottomAccessory(isEnabled: audioPlayer.currentSong != nil) {
            MiniPlayerBar(
                onOpenNowPlaying: { showNowPlaying = true },
                onOpenQueue: { showQueueSheet = true }
            )
            .environment(router)
        }
        .environment(router)
        .fullScreenCover(isPresented: $showNowPlaying) {
            NowPlayingSheet()
                .environment(router)
                .environment(themeManager)
                .environment(downloadManager)
        }
        .sheet(isPresented: $showQueueSheet) {
            PlaybackQueueSheet()
                .environment(themeManager)
        }
        .task {
            LibraryDefaults.ensureFavoritesPlaylist(in: modelContext)
            downloadManager.syncWithModelContext(modelContext)
            audioPlayer.localFileLookup = { [downloadManager] songId in
                downloadManager.localFileURL(forSongId: songId)
            }
            await ncmService.refreshAccountStatus()
        }
    }
}

#Preview {
    ThemedRootContainer {
        ContentView()
    }
    .modelContainer(for: [LocalTrack.self, CustomPlaylist.self, SavedPlaylistSong.self, SavedOnlinePlaylist.self, SavedAlbum.self], inMemory: true)
    .environment(NCMService())
    .environment(AudioPlayerManager())
    .environment(ThemeManager())
    .environment(SongDownloadManager())
}
