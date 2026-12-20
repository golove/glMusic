//
//  MusicRankingsView.swift
//  glMusic-ios
//
//  Created by go love on 12/10/26.
//

import SwiftUI

struct MusicRankingsView: View {
    var pageInsets: EdgeInsets = EdgeInsets(top: 158, leading: 0, bottom: 112, trailing: 0)

    @Environment(NCMService.self) private var ncmService

    @State private var toplists: [NCMPlaylist] = []
    @State private var isLoading = false
    @State private var errorMessage: String?

    private var officialCharts: [NCMPlaylist] {
        toplists.filter { !$0.tracksPreview.isEmpty }
    }

    private var globalCharts: [NCMPlaylist] {
        toplists.filter { $0.tracksPreview.isEmpty }
    }

    private let gridColumns = [
        GridItem(.adaptive(minimum: 106, maximum: 160), spacing: 12)
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Color.clear.frame(height: pageInsets.top)

                if isLoading && toplists.isEmpty {
                    DiscoverLoadingView(message: "正在加载音乐排行榜...")
                } else if let errorMessage, toplists.isEmpty {
                    DiscoverErrorView(message: errorMessage) {
                        Task { await loadRankings(force: true) }
                    }
                } else if toplists.isEmpty {
                    ContentUnavailableView("暂无排行榜数据", systemImage: "chart.bar")
                        .padding(.top, 40)
                } else {
                    LazyVStack(alignment: .leading, spacing: 24) {
                        if !officialCharts.isEmpty {
                            VStack(alignment: .leading, spacing: 12) {
                                SectionHeaderView(title: "官方榜", subtitle: "实时追踪热门曲目")
                                    .padding(.horizontal, 16)

                                VStack(spacing: 12) {
                                    ForEach(officialCharts) { chart in
                                        NavigationLink {
                                            PlaylistDetailView(
                                                playlistId: chart.id,
                                                initialTitle: chart.name,
                                                initialCoverURL: chart.coverLargeURL
                                            )
                                        } label: {
                                            OfficialChartCard(chart: chart)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal, 16)
                            }
                        }

                        if !globalCharts.isEmpty {
                            VStack(alignment: .leading, spacing: 12) {
                                SectionHeaderView(title: "精选与全球榜", subtitle: "全球音乐风向标")
                                    .padding(.horizontal, 16)

                                LazyVGrid(columns: gridColumns, spacing: 14) {
                                    ForEach(globalCharts) { chart in
                                        NavigationLink {
                                            PlaylistDetailView(
                                                playlistId: chart.id,
                                                initialTitle: chart.name,
                                                initialCoverURL: chart.coverLargeURL
                                            )
                                        } label: {
                                            GlobalChartCard(chart: chart)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal, 16)
                            }
                        }
                    }
                    .padding(.vertical, 12)
                }

                Color.clear.frame(height: pageInsets.bottom)
            }
        }
        .background(Color.clear)
        .contentMargins(.top, pageInsets.top, for: .scrollIndicators)
        .contentMargins(.bottom, pageInsets.bottom, for: .scrollIndicators)
        .ignoresSafeArea(.all, edges: [.top, .bottom])
        .refreshable {
            await loadRankings(force: true)
        }
        .task {
            await loadRankings(force: false)
        }
    }

    private func loadRankings(force: Bool) async {
        if !force && !toplists.isEmpty { return }
        isLoading = true
        errorMessage = nil
        do {
            toplists = try await ncmService.fetchToplistDetail()
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}

// MARK: - Chart Cards

private struct OfficialChartCard: View {
    let chart: NCMPlaylist

    @Environment(\.colorScheme) private var colorScheme
    @Environment(ThemeManager.self) private var themeManager: ThemeManager?

    private var accent: Color {
        themeManager?.accentColor(for: colorScheme) ?? Color.accentColor
    }

    private func rankBadgeColor(_ index: Int) -> Color {
        switch index {
        case 0: return accent
        case 1: return .orange
        default: return .secondary
        }
    }

    var body: some View {
        HStack(spacing: 14) {
            ZStack(alignment: .bottomLeading) {
                ArtworkImage(url: chart.coverURL, cornerRadius: 14, placeholderIcon: "chart.bar.fill")
                    .frame(width: 100, height: 100)
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.6)
                    }

                if let freq = chart.updateFrequency, !freq.isEmpty {
                    Text(freq)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(.black.opacity(0.58), in: Capsule())
                        .padding(6)
                }
            }
            .shadow(color: .black.opacity(0.08), radius: 6, y: 3)

            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text(chart.name)
                        .font(.subheadline.bold())
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }

                ForEach(Array(chart.tracksPreview.prefix(3).enumerated()), id: \.offset) { index, track in
                    HStack(spacing: 6) {
                        Text("\(index + 1)")
                            .font(.caption2.bold().monospacedDigit())
                            .foregroundStyle(.white)
                            .frame(width: 16, height: 16)
                            .background(rankBadgeColor(index), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        Text(track.first)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text("- \(track.second)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
        }
        .padding(12)
        .frostedBackground(in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: .black.opacity(0.05), radius: 8, y: 3)
    }
}

private struct GlobalChartCard: View {
    let chart: NCMPlaylist

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ZStack(alignment: .bottomLeading) {
                ArtworkImage(url: chart.coverURL, cornerRadius: 14, placeholderIcon: "chart.bar.fill")
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.6)
                    }

                if let freq = chart.updateFrequency, !freq.isEmpty {
                    Text(freq)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.black.opacity(0.55), in: Capsule())
                        .padding(6)
                }
            }
            .shadow(color: .black.opacity(0.07), radius: 6, y: 3)

            Text(chart.name)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
        }
    }
}

#Preview {
    NavigationStack {
        MusicRankingsView()
    }
    .environment(NCMService())
}
