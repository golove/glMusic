//
//  DiscoverMusicView.swift
//  glMusic-ios
//
//  Created by go love on 12/10/26.
//

import NeteaseCloudMusicAPI
import SwiftData
import SwiftUI

struct DiscoverMusicView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(NCMService.self) private var ncmService
    @Environment(AppRouter.self) private var router
    @Environment(ThemeManager.self) private var themeManager: ThemeManager?

    @State private var selection = 0
    @State private var visitedTabs: Set<Int> = [0]
    @State private var preloadTask: Task<Void, Never>?
    @State private var showAccountSheet = false
    @State private var showThemeSheet = false
    private let tabs = ["为你推荐", "新歌", "歌单", "排行榜"]

    private var accent: Color {
        themeManager?.accentColor(for: colorScheme) ?? Color.accentColor
    }

    var body: some View {
        @Bindable var router = router

        NavigationStack(path: $router.discoverPath) {
            GeometryReader { safeProxy in
                let topInset = safeProxy.safeAreaInsets.top
                let bottomInset = safeProxy.safeAreaInsets.bottom
                let fullWidth = safeProxy.size.width
                let fullHeight = safeProxy.size.height + topInset + bottomInset
                let pageInsets = EdgeInsets(
                    top: topInset + 96,
                    leading: 0,
                    bottom: bottomInset + 16,
                    trailing: 0
                )

                ZStack(alignment: .top) {
                    AppPageBackground()
                        .frame(width: fullWidth, height: fullHeight)

                    SwipeableTabPager(
                        pageCount: tabs.count,
                        selection: $selection,
                        pageWidth: fullWidth,
                        pageHeight: fullHeight,
                        onSettled: handleTabSettled
                    ) { index in
                        switch index {
                        case 0:
                            if visitedTabs.contains(0) {
                                RecommendView(pageInsets: pageInsets)
                            } else {
                                DiscoverLoadingView(message: "正在加载推荐...")
                            }
                        case 1:
                            if visitedTabs.contains(1) {
                                NewSongsView(pageInsets: pageInsets)
                            } else {
                                DiscoverLoadingView(message: "正在加载新歌...")
                            }
                        case 2:
                            if visitedTabs.contains(2) {
                                MusicListView(pageInsets: pageInsets)
                            } else {
                                DiscoverLoadingView(message: "正在加载歌单...")
                            }
                        default:
                            if visitedTabs.contains(3) {
                                MusicRankingsView(pageInsets: pageInsets)
                            } else {
                                DiscoverLoadingView(message: "正在加载排行榜...")
                            }
                        }
                    }

                    topFloatingHeader(topInset: topInset)

                    VStack {
                        Spacer()
                        ProgressiveEdgeBlur(edge: .bottom, tintOpacity: 0.22)
                            .frame(height: max(116, bottomInset + 38))
                    }
                    .frame(width: fullWidth, height: fullHeight)
                    .allowsHitTesting(false)
                }
                .frame(width: fullWidth, height: fullHeight, alignment: .top)
                .offset(y: -topInset)
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showAccountSheet) {
                AccountAndUnblockSheet()
            }
            .sheet(isPresented: $showThemeSheet) {
                ThemePickerSheet()
            }
            .withAppRouteDestinations()
        }
        .task {
            scheduleAdjacentPreload(around: selection, delayMs: 400)
        }
        .onDisappear {
            preloadTask?.cancel()
        }
    }

    private func handleTabSettled(_ index: Int) {
        if !visitedTabs.contains(index) {
            visitedTabs.insert(index)
        }
        scheduleAdjacentPreload(around: index, delayMs: 320)
    }

    private func scheduleAdjacentPreload(around index: Int, delayMs: Int) {
        preloadTask?.cancel()
        preloadTask = Task {
            try? await Task.sleep(for: .milliseconds(delayMs))
            guard !Task.isCancelled else { return }
            let neighbors = [index + 1, index - 1].filter { $0 >= 0 && $0 < tabs.count && !visitedTabs.contains($0) }
            for neighbor in neighbors {
                visitedTabs.insert(neighbor)
                try? await Task.sleep(for: .milliseconds(160))
                guard !Task.isCancelled else { return }
            }
        }
    }

    private func topFloatingHeader(topInset: CGFloat) -> some View {
        ZStack(alignment: .top) {
            ProgressiveEdgeBlur(edge: .top, tintOpacity: 0.26)
                .frame(height: topInset + 118)

            VStack(spacing: 10) {
                ZStack {
                    Text("让好音乐，发生。")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.primary)

                    HStack {
                        Button {
                            showThemeSheet = true
                        } label: {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(
                                        LinearGradient(
                                            colors: themeManager?.currentTheme.previewColors ?? [accent, accent],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .frame(width: 14, height: 14)
                                Image(systemName: "paintpalette")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.primary)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(.ultraThinMaterial, in: Capsule())
                            .overlay(
                                Capsule()
                                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.6)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("切换主题配色")

                        Spacer()
                        Button {
                            showAccountSheet = true
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: ncmService.isLoggedIn ? "person.crop.circle.fill" : "person.crop.circle")
                                    .font(.body)
                                    .foregroundStyle(ncmService.isLoggedIn ? accent : Color.primary)
                                if ncmService.accountProfile?.isVIP == true {
                                    Text("VIP")
                                        .font(.system(size: 10, weight: .heavy))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1.5)
                                        .background(
                                            LinearGradient(colors: [.orange, accent], startPoint: .leading, endPoint: .trailing),
                                            in: Capsule()
                                        )
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(.ultraThinMaterial, in: Capsule())
                            .overlay(
                                Capsule()
                                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.6)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("账号与 VIP 音源设置")
                    }
                }
                .frame(height: 34)

                CapsuleTabBar(tabs: tabs, selection: $selection)
            }
            .padding(.horizontal, 16)
            .padding(.top, topInset + 2)
        }
    }
}

#Preview {
    DiscoverMusicView()
        .modelContainer(for: [LocalTrack.self, CustomPlaylist.self, SavedPlaylistSong.self, SavedOnlinePlaylist.self, SavedAlbum.self], inMemory: true)
        .environment(NCMService())
        .environment(AudioPlayerManager())
        .environment(AppRouter())
}
