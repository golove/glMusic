//
//  glMusic_iosApp.swift
//  glMusic-ios
//
//  Created by go love on 12/8/26.
//

import SwiftUI
import SwiftData

@main
struct glMusic_iosApp: App {
    @State private var ncmService = NCMService()
    @State private var audioPlayer = AudioPlayerManager()
    @State private var themeManager = ThemeManager()
    @State private var downloadManager = SongDownloadManager()

    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            
            LocalTrack.self,
            CustomPlaylist.self,
            SavedPlaylistSong.self,
            SavedOnlinePlaylist.self,
            SavedAlbum.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            ThemedRootContainer {
                ContentView()
            }
            .environment(ncmService)
            .environment(audioPlayer)
            .environment(themeManager)
            .environment(downloadManager)
            .task {
                WidgetSyncManager.shared.configure(
                    audioPlayer: audioPlayer,
                    modelContainer: sharedModelContainer,
                    ncmService: ncmService
                )
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
                WidgetSyncManager.shared.processPendingCommandIfAny()
            }
        }
        .modelContainer(sharedModelContainer)
    }
}
