//
//  RadioDetailView.swift
//  glMusic
//
//  Created by go love on 10/31/26.
//

import SwiftUI
import os

struct RadioDetailView: View {
    let radioId: Int
    var onBack: (() -> Void)?
    @Environment(PlayerManager.self) private var player

    @State private var radio: APIDJRadio?
    @State private var programs: [APIDJProgram] = []
    @State private var songs: [APISong] = []
    @State private var isLoading = true

    private var compactSubtitle: String? {
        var parts: [String] = []
        if let nick = radio?.djHost?.nickname, !nick.isEmpty {
            parts.append(nick)
        }
        if let pCount = radio?.programCount, pCount > 0 {
            parts.append(String(format: "%d 期节目".localized, pCount))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var body: some View {
        CollapsingDetailScrollView(
            onBack: onBack,
            coverURL: radio?.displayCover ?? radio?.picUrl,
            coverPlaceholderIcon: "dot.radiowaves.left.and.right",
            title: radio?.name ?? "电台详情".localized,
            compactSubtitle: compactSubtitle,
            expandedCoverSize: 140,
            expandedHeaderHeight: 164,
            collapsedHeaderHeight: 60,
            tableHeaderHeight: 22
        ) {
            VStack(alignment: .leading, spacing: 6) {
                if let cat = radio?.category, !cat.isEmpty {
                    Text(cat)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.pink)
                        .textCase(.uppercase)
                }

                Text(radio?.name ?? "电台详情".localized)
                    .font(.system(size: 22, weight: .bold))
                    .lineLimit(1)

                HStack(spacing: 8) {
                    if let djUser = radio?.djHost {
                        if let avatar = djUser.displayAvatar ?? djUser.avatarUrl {
                            CachedAsyncCoverView(
                                urlString: avatar,
                                placeholderIcon: "person.fill",
                                targetSize: 18,
                                cornerRadius: 9,
                                cancelOnDisappear: true,
                                fixedSize: true
                            )
                        }
                        Text(djUser.nickname ?? "主播".localized)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                    }

                    if let countText = radio?.displaySubCount, !countText.isEmpty {
                        Text("·").foregroundStyle(.tertiary)
                        Text(countText).font(.system(size: 12)).foregroundStyle(.secondary)
                    }

                    if let pCount = radio?.programCount, pCount > 0 {
                        Text("·").foregroundStyle(.tertiary)
                        Text(String(format: "%d 期节目".localized, pCount))
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer(minLength: 4)

                PlaybackActionBar(songs: songs, playTitle: "播放全部".localized)
                    .padding(.bottom, 14)
            }
            .padding(.top, 10)
            .frame(height: 164)
        } compactTrailing: {
            if !songs.isEmpty {
                PlaybackActionBar(
                    songs: songs,
                    playTitle: "播放全部".localized,
                    isCompact: true
                )
            }
        } tableHeader: {
            HStack(spacing: 0) {
                Text("#").frame(width: 36, alignment: .center)
                Text("节目名称".localized).frame(maxWidth: .infinity, alignment: .leading)
                Text("收听量".localized).frame(width: 120, alignment: .leading)
                Image(systemName: "clock").frame(width: 70, alignment: .trailing)
                Text("").frame(width: 60)
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 24)
            .padding(.bottom, 6)
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                if isLoading {
                    ProgressView("正在加载电台节目...".localized)
                        .frame(maxWidth: .infinity, minHeight: 220)
                } else if programs.isEmpty {
                    ContentStateView(
                        icon: "dot.radiowaves.left.and.right",
                        title: "暂无电台节目".localized,
                        iconSize: 40,
                        minHeight: 220
                    )
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(programs.indexed()) { item in
                            RadioProgramRow(
                                program: item.element,
                                index: item.index + 1,
                                isPlaying: player.currentSong?.id == item.element.mainSong?.id,
                                onPlay: { playProgram(at: item.index) }
                            )
                            .onTapGesture(count: 2) {
                                playProgram(at: item.index)
                            }
                        }
                    }

                    if let desc = radio?.displayDesc, !desc.isEmpty {
                        ExpandableDescriptionView(title: "电台介绍".localized, text: desc)
                            .padding(.horizontal, 24)
                            .padding(.top, 28)
                    }

                    Spacer(minLength: 90)
                }
            }
        }
        .task { await loadData() }
    }

    private func playProgram(at index: Int) {
        guard index >= 0 && index < songs.count else { return }
        player.playAll(songs, from: index)
    }

    private func loadData() async {
        isLoading = true
        do {
            async let detailFetch = NetworkManager.shared.djRadioDetail(rid: radioId)
            async let programsFetch = NetworkManager.shared.djRadioPrograms(rid: radioId, limit: 60)
            let (fetchedRadio, fetchedProgs) = try await (detailFetch, programsFetch)
            radio = fetchedRadio
            programs = fetchedProgs
            songs = fetchedProgs.compactMap(\.asAPISong)
        } catch {
            AppLogger.ui.error("加载电台详情失败: \(error.localizedDescription, privacy: .public)")
        }
        isLoading = false
    }
}
