//
//  HistoryView.swift
//  glMusic
//
//  Created by go love on 11/8/26.
//

import SwiftUI

struct HistoryView: View {
    @Binding var selection: String?
    @Environment(PlayerManager.self) private var player
    @Environment(ThemeManager.self) private var themeManager
    @Environment(LanguageManager.self) private var languageManager

    @State private var historyManager = HistoryManager.shared
    @State private var searchText = ""
    @State private var showClearConfirm = false
    @State private var hoveredItemId: String?

    init(selection: Binding<String?>? = nil) {
        self._selection = selection ?? .constant("history")
    }

    private var filteredItems: [PlayHistoryItem] {
        if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return historyManager.historyItems
        }
        let query = searchText.lowercased()
        return historyManager.historyItems.filter { item in
            item.song.name.lowercased().contains(query) ||
            item.song.displayArtist.lowercased().contains(query) ||
            item.song.displayAlbum.lowercased().contains(query)
        }
    }

    private var filteredSongs: [APISong] {
        filteredItems.map(\.song)
    }

    var body: some View {
        ScrollView {
            if historyManager.historyItems.isEmpty {
                emptyStateView
                    .padding(.top, 40)
            } else if filteredItems.isEmpty {
                noSearchResultView
                    .padding(.top, 40)
            } else {
                // 歌曲列表
                LazyVStack(spacing: 0) {
                    ForEach(filteredItems.indexed()) { row in
                        HistoryRowView(
                            item: row.element,
                            index: row.index + 1,
                            allSongs: filteredSongs,
                            onRemove: {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    historyManager.remove(item: row.element)
                                }
                            }
                        )
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 120)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            // MARK: - Header (常驻置顶)
            VStack(alignment: .leading, spacing: 0) {
                // 第一行：标题 + 副标题 (左侧)；搜索框 + 清空按钮 (右侧)
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("播放历史".localized)
                            .font(.system(size: 30, weight: .bold))

                        if !historyManager.historyItems.isEmpty {
                            Text(
                                String(
                                    format: "%d 首歌曲 · %@".localized,
                                    historyManager.historyItems.count,
                                    "记录您最近播放过的音乐".localized
                                )
                            )
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer()

                    // 右侧搜索框与清空按钮
                    if !historyManager.historyItems.isEmpty {
                        HStack(spacing: 12) {
                            searchBar

                            Button {
                                showClearConfirm = true
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "trash")
                                        .font(.system(size: 11))
                                    Text("清空历史".localized)
                                        .font(.system(size: 12, weight: .medium))
                                }
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.primary.opacity(0.04))
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                            .help("清空历史".localized)
                        }
                    }
                }
                .padding(.horizontal, 28)
                .padding(.top, 16)
                .padding(.bottom, 12)

                // 第二行：操作栏 (播放全部 / 随机播放) 与表头 (仅在有过滤数据时显示)
                if !filteredItems.isEmpty {
                    HStack(spacing: 10) {
                        Button {
                            player.playAll(filteredSongs, from: 0)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 11))
                                Text("播放全部".localized)
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(themeManager.accentColor, in: Capsule())
                        }
                        .buttonStyle(.plain)

                        Button {
                            player.playAll(filteredSongs.shuffled(), from: 0)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "shuffle")
                                    .font(.system(size: 11))
                                Text("随机播放".localized)
                                    .font(.system(size: 12, weight: .medium))
                            }
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(Color.primary.opacity(0.06), in: Capsule())
                        }
                        .buttonStyle(.plain)

                        Spacer()
                    }
                    .padding(.horizontal, 28)
                    .padding(.bottom, 12)

                    // 表头
                    tableHeader
                        .padding(.horizontal, 28)
                        .padding(.bottom, 6)

                    Divider()
                        .padding(.horizontal, 28)
                        .opacity(0.4)
                }
            }
            .background(.ultraThinMaterial)
        }
        .alert("清空播放历史".localized, isPresented: $showClearConfirm) {
            Button("取消".localized, role: .cancel) {}
            Button("清空".localized, role: .destructive) {
                withAnimation(.easeInOut(duration: 0.2)) {
                    historyManager.clearAll()
                }
            }
        } message: {
            Text("确定要清空所有的播放记录吗？清空后不可恢复。".localized)
        }
    }

    // MARK: - Search Bar

    private var searchBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .font(.system(size: 11))

            TextField("搜索播放历史...".localized, text: $searchText)
                .textFieldStyle(.plain)
                .font(.system(size: 12))

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .font(.system(size: 11))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.primary.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(Color.primary.opacity(0.08), lineWidth: 0.5)
        )
        .frame(width: 200)
    }

    // MARK: - Table Header

    private var tableHeader: some View {
        HStack(spacing: 0) {
            Text("#")
                .frame(width: 36, alignment: .center)

            Text("歌曲".localized)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 10)

            Text("歌手".localized)
                .frame(width: 160, alignment: .leading)

            Text("专辑".localized)
                .frame(width: 150, alignment: .leading)

            Text("播放时间".localized)
                .frame(width: 120, alignment: .leading)

            Text("时长".localized)
                .frame(width: 60, alignment: .trailing)
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(.secondary)
    }

    // MARK: - Empty States

    private var emptyStateView: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 80)

            ZStack {
                Circle()
                    .fill(themeManager.accentColor.opacity(0.1))
                    .frame(width: 80, height: 80)

                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 38))
                    .foregroundStyle(themeManager.accentColor)
            }

            VStack(spacing: 6) {
                Text("暂无播放历史".localized)
                    .font(.system(size: 18, weight: .bold))

                Text("开始听歌后，播放过的歌曲将自动记录在这里".localized)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 120)
        }
        .frame(maxWidth: .infinity)
    }

    private var noSearchResultView: some View {
        VStack(spacing: 12) {
            Spacer(minLength: 80)

            Image(systemName: "magnifyingglass")
                .font(.system(size: 36))
                .foregroundStyle(.secondary.opacity(0.5))

            Text(String(format: "未找到与“%@”相关的播放记录".localized, searchText))
                .font(.system(size: 13))
                .foregroundStyle(.secondary)

            Button("清除搜索".localized) {
                searchText = ""
            }
            .buttonStyle(.plain)
            .font(.system(size: 12))
            .foregroundStyle(themeManager.accentColor)

            Spacer(minLength: 120)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - History Row View
