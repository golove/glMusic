//
//  AmbientMeshGradientView.swift
//  glMusic
//
//  Created by go love on 11/12/26.
//

import SwiftUI
import AppKit
import QuartzCore

// MARK: - 封面多维自适应调色板模型

struct ArtworkColorPalette: Equatable {
    let primary: NSColor
    let secondary: NSColor
    let accent: NSColor
    let ambient: NSColor
    let baseBackground: NSColor

    var colors: [NSColor] {
        [primary, secondary, accent, ambient]
    }
}

// MARK: - 封面多维自适应调色板提取器 (高效极速采样 + Apple Music 风格色彩生动度与互补色映射)

final class ArtworkColorExtractor: @unchecked Sendable {
    static let shared = ArtworkColorExtractor()

    private let cache = NSCache<NSString, PaletteBox>()

    private final class PaletteBox {
        let palette: ArtworkColorPalette
        init(_ palette: ArtworkColorPalette) { self.palette = palette }
    }

    private init() {
        cache.countLimit = 100
    }

    /// 从封面位图提取自适应流光调色板
    func extractPalette(from image: NSImage?, forSongId songId: Int) -> ArtworkColorPalette {
        let key = "\(songId)" as NSString
        if let cached = cache.object(forKey: key)?.palette {
            return cached
        }

        let palette: ArtworkColorPalette
        if let image = image,
           let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            palette = extractFromCGImage(cgImage)
        } else {
            palette = defaultPalette()
        }

        cache.setObject(PaletteBox(palette), forKey: key)
        return palette
    }

    private struct ColorSample {
        let hue: CGFloat
        let saturation: CGFloat
        let brightness: CGFloat
        let color: NSColor
        let score: CGFloat
    }

    private func extractFromCGImage(_ cgImage: CGImage) -> ArtworkColorPalette {
        // 使用 24x24 快速降采样像素网格分析色彩（耗时 < 0.4ms）
        let width = 24
        let height = 24
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        var rawData = [UInt8](repeating: 0, count: width * height * 4)

        guard let context = CGContext(
            data: &rawData,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ) else {
            return defaultPalette()
        }

        context.interpolationQuality = .medium
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        let (samples, maxSat) = collectSamples(from: rawData, width: width, height: height)

        // 若专辑封面纯黑白/极暗灰度，提供现代高级感极光冷色系
        guard maxSat >= 0.15, !samples.isEmpty else {
            return defaultPalette()
        }

        let sorted = samples.sorted { $0.score > $1.score }
        guard let first = sorted.first else {
            return defaultPalette()
        }

        // 查找与第一主色存在明显色相差异的副色 (色相差 >= 45°)
        let secondaryCandidate = sorted.first { sample in
            let diff = abs(sample.hue - first.hue)
            let circularDiff = min(diff, 1.0 - diff)
            return circularDiff >= 0.15 && sample.saturation >= 0.22
        }

        // 查找第三种独特对比色
        let accentCandidate = sorted.first { sample in
            guard let sec = secondaryCandidate else { return false }
            let diff1 = abs(sample.hue - first.hue)
            let circularDiff1 = min(diff1, 1.0 - diff1)
            let diff2 = abs(sample.hue - sec.hue)
            let circularDiff2 = min(diff2, 1.0 - diff2)
            return circularDiff1 >= 0.12 && circularDiff2 >= 0.12 && sample.saturation >= 0.22
        }

        return buildPalette(
            from: first,
            secondaryCandidate: secondaryCandidate,
            accentCandidate: accentCandidate
        )
    }

    private func collectSamples(
        from rawData: [UInt8],
        width: Int,
        height: Int
    ) -> (samples: [ColorSample], maxSat: CGFloat) {
        var samples: [ColorSample] = []
        var maxSat: CGFloat = 0.0

        for posY in 0..<height {
            for posX in 0..<width {
                let offset = (posY * width + posX) * 4
                let alphaChannel = CGFloat(rawData[offset + 3]) / 255.0
                if alphaChannel < 0.5 { continue }

                let redVal = CGFloat(rawData[offset]) / 255.0
                let greenVal = CGFloat(rawData[offset + 1]) / 255.0
                let blueVal = CGFloat(rawData[offset + 2]) / 255.0

                let nsColor = NSColor(srgbRed: redVal, green: greenVal, blue: blueVal, alpha: 1.0)
                var hueVal: CGFloat = 0, satVal: CGFloat = 0, briVal: CGFloat = 0, alphaVal: CGFloat = 0
                nsColor.getHue(&hueVal, saturation: &satVal, brightness: &briVal, alpha: &alphaVal)

                if satVal > maxSat {
                    maxSat = satVal
                }

                // 过滤死黑与极高亮灰白噪点
                if briVal < 0.12 || (satVal < 0.10 && (briVal < 0.20 || briVal > 0.94)) {
                    continue
                }

                let score = satVal * 0.70 + briVal * 0.30
                samples.append(ColorSample(
                    hue: hueVal,
                    saturation: satVal,
                    brightness: briVal,
                    color: nsColor,
                    score: score
                ))
            }
        }
        return (samples, maxSat)
    }

    private func buildPalette(
        from first: ColorSample,
        secondaryCandidate: ColorSample?,
        accentCandidate: ColorSample?
    ) -> ArtworkColorPalette {
        let isWarmEarthTone = (first.hue >= 0.03 && first.hue <= 0.15)

        let primaryVibrant: NSColor
        let secondaryVibrant: NSColor
        let accentVibrant: NSColor
        let ambientVibrant: NSColor

        if isWarmEarthTone && secondaryCandidate == nil {
            // 人像/大地暖色调：日落珊瑚粉橙 + 皇家靛蓝 + 炫彩兰花紫 + 深海碧青
            primaryVibrant = NSColor(hue: 0.02, saturation: 0.88, brightness: 0.82, alpha: 1.0)
            secondaryVibrant = NSColor(hue: 0.66, saturation: 0.78, brightness: 0.72, alpha: 1.0)
            accentVibrant = NSColor(hue: 0.82, saturation: 0.82, brightness: 0.76, alpha: 1.0)
            ambientVibrant = NSColor(hue: 0.52, saturation: 0.74, brightness: 0.60, alpha: 1.0)
        } else {
            primaryVibrant = makeVibrantColor(
                hue: first.hue,
                saturation: first.saturation,
                brightness: first.brightness
            )

            if let sec = secondaryCandidate {
                secondaryVibrant = makeVibrantColor(
                    hue: sec.hue,
                    saturation: sec.saturation,
                    brightness: sec.brightness
                )
            } else {
                let secHue = (first.hue + 0.55).truncatingRemainder(dividingBy: 1.0)
                secondaryVibrant = NSColor(hue: secHue, saturation: 0.78, brightness: 0.70, alpha: 1.0)
            }

            if let acc = accentCandidate {
                accentVibrant = makeVibrantColor(
                    hue: acc.hue,
                    saturation: acc.saturation,
                    brightness: acc.brightness
                )
            } else {
                let accHue = (first.hue + 0.78).truncatingRemainder(dividingBy: 1.0)
                accentVibrant = NSColor(hue: accHue, saturation: 0.82, brightness: 0.76, alpha: 1.0)
            }

            let ambHue = (first.hue + 0.35).truncatingRemainder(dividingBy: 1.0)
            ambientVibrant = NSColor(hue: ambHue, saturation: 0.72, brightness: 0.56, alpha: 1.0)
        }

        // 底色永远采用深邃的太空黑曜石暗夜底色 (#0A0C14)，绝不使用浑浊深棕作为画布底色！
        let baseBg = NSColor(srgbRed: 0.04, green: 0.05, blue: 0.08, alpha: 1.0)

        return ArtworkColorPalette(
            primary: primaryVibrant,
            secondary: secondaryVibrant,
            accent: accentVibrant,
            ambient: ambientVibrant,
            baseBackground: baseBg
        )
    }

    private func makeVibrantColor(hue: CGFloat, saturation: CGFloat, brightness: CGFloat) -> NSColor {
        let boostedSat = max(0.75, min(0.98, saturation * 1.35))
        let boostedBri = max(0.60, min(0.85, brightness * 1.25))
        return NSColor(hue: hue, saturation: boostedSat, brightness: boostedBri, alpha: 1.0)
    }

    func defaultPalette() -> ArtworkColorPalette {
        ArtworkColorPalette(
            primary: NSColor(srgbRed: 0.38, green: 0.46, blue: 0.75, alpha: 1.0),
            secondary: NSColor(srgbRed: 0.54, green: 0.36, blue: 0.70, alpha: 1.0),
            accent: NSColor(srgbRed: 0.28, green: 0.58, blue: 0.68, alpha: 1.0),
            ambient: NSColor(srgbRed: 0.44, green: 0.38, blue: 0.62, alpha: 1.0),
            baseBackground: NSColor(srgbRed: 0.04, green: 0.05, blue: 0.08, alpha: 1.0)
        )
    }
}

private extension Array {
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
