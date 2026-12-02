import SwiftUI
import AppKit

// MARK: - NSViewRepresentable 桥接

struct FluidAuraRepresentable: NSViewRepresentable {
    let artwork: NSImage?
    let songId: Int
    let isPlaying: Bool
    let isFluidMotionEnabled: Bool

    func makeNSView(context: Context) -> FluidAuraNSView {
        let view = FluidAuraNSView()
        let palette = ArtworkColorExtractor.shared.extractPalette(from: artwork, forSongId: songId)
        view.update(
            palette: palette,
            songId: songId,
            isPlaying: isPlaying,
            isFluidMotionEnabled: isFluidMotionEnabled
        )
        return view
    }

    func updateNSView(_ nsView: FluidAuraNSView, context: Context) {
        let palette = ArtworkColorExtractor.shared.extractPalette(from: artwork, forSongId: songId)
        nsView.update(
            palette: palette,
            songId: songId,
            isPlaying: isPlaying,
            isFluidMotionEnabled: isFluidMotionEnabled
        )
    }
}

// MARK: - Apple Music 风格微光流体动态背景 (0.0% CPU 占用 + 通透生动绚丽)

struct AmbientMeshGradientView: View {
    @Environment(PlayerManager.self) private var player
    let artwork: NSImage?
    let songId: Int

    var body: some View {
        ZStack {
            FluidAuraRepresentable(
                artwork: artwork,
                songId: songId,
                isPlaying: player.isPlaying,
                isFluidMotionEnabled: LyricsStyleManager.shared.isFluidMotionEnabled
            )

            // Apple Music 柔和光影暗角蒙版 (中间纯净透明无黑纱，保留 100% 鲜明光彩)
            LinearGradient(
                colors: [
                    Color.black.opacity(0.30),
                    Color.clear,
                    Color.black.opacity(0.36)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
    }
}
