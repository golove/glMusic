//
//  ThemeManager.swift
//  glMusic-ios
//
//  Created by go love on 12/12/26.
//

import Observation
import SwiftUI

enum AppColorTheme: String, CaseIterable, Identifiable, Sendable {
    case coral
    case oceanMint
    case skyBlue
    case sageGreen
    case lavender
    case sunsetPeach

    var id: String { rawValue }

    var title: String {
        switch self {
        case .coral: return "珊瑚绯红"
        case .oceanMint: return "海风薄荷"
        case .skyBlue: return "晴空蔚蓝"
        case .sageGreen: return "鼠尾草绿"
        case .lavender: return "薰衣草紫"
        case .sunsetPeach: return "落日柑橘"
        }
    }

    var subtitle: String {
        switch self {
        case .coral: return "经典活力"
        case .oceanMint: return "清新海浪"
        case .skyBlue: return "澄澈晴空"
        case .sageGreen: return "森系松弛"
        case .lavender: return "温柔暮紫"
        case .sunsetPeach: return "落日余温"
        }
    }

    var previewColors: [Color] {
        switch self {
        case .coral:
            return [Color(red: 0.98, green: 0.18, blue: 0.28), Color(red: 1.00, green: 0.48, blue: 0.56)]
        case .oceanMint:
            return [Color(red: 0.05, green: 0.70, blue: 0.60), Color(red: 0.22, green: 0.78, blue: 0.88)]
        case .skyBlue:
            return [Color(red: 0.16, green: 0.49, blue: 0.96), Color(red: 0.42, green: 0.74, blue: 1.00)]
        case .sageGreen:
            return [Color(red: 0.18, green: 0.64, blue: 0.42), Color(red: 0.52, green: 0.82, blue: 0.58)]
        case .lavender:
            return [Color(red: 0.47, green: 0.35, blue: 0.96), Color(red: 0.74, green: 0.62, blue: 1.00)]
        case .sunsetPeach:
            return [Color(red: 0.95, green: 0.44, blue: 0.16), Color(red: 1.00, green: 0.67, blue: 0.40)]
        }
    }

    func accentColor(for colorScheme: ColorScheme) -> Color {
        switch (self, colorScheme) {
        case (.coral, .light):
            return Color(red: 0.980, green: 0.176, blue: 0.282)
        case (.coral, .dark):
            return Color(red: 1.000, green: 0.275, blue: 0.388)
        case (.oceanMint, .light):
            return Color(red: 0.047, green: 0.686, blue: 0.584)
        case (.oceanMint, .dark):
            return Color(red: 0.180, green: 0.835, blue: 0.745)
        case (.skyBlue, .light):
            return Color(red: 0.157, green: 0.490, blue: 0.960)
        case (.skyBlue, .dark):
            return Color(red: 0.360, green: 0.650, blue: 1.000)
        case (.sageGreen, .light):
            return Color(red: 0.180, green: 0.635, blue: 0.420)
        case (.sageGreen, .dark):
            return Color(red: 0.320, green: 0.820, blue: 0.560)
        case (.lavender, .light):
            return Color(red: 0.470, green: 0.350, blue: 0.955)
        case (.lavender, .dark):
            return Color(red: 0.660, green: 0.560, blue: 1.000)
        case (.sunsetPeach, .light):
            return Color(red: 0.945, green: 0.440, blue: 0.160)
        case (.sunsetPeach, .dark):
            return Color(red: 1.000, green: 0.580, blue: 0.290)
        @unknown default:
            return previewColors[0]
        }
    }

    func secondaryGlowColor(for colorScheme: ColorScheme) -> Color {
        switch (self, colorScheme) {
        case (.coral, _):
            return Color.indigo
        case (.oceanMint, _):
            return Color.cyan
        case (.skyBlue, _):
            return Color.teal
        case (.sageGreen, _):
            return Color.mint
        case (.lavender, _):
            return Color.pink
        case (.sunsetPeach, _):
            return Color.pink
        }
    }

    func backgroundGradientColors(for colorScheme: ColorScheme) -> [Color] {
        switch (self, colorScheme) {
        case (.coral, .light):
            return [Color(red: 0.995, green: 0.905, blue: 0.915), Color(red: 0.985, green: 0.930, blue: 0.955), Color(red: 0.935, green: 0.905, blue: 0.985)]
        case (.coral, .dark):
            return [Color(red: 0.175, green: 0.085, blue: 0.115), Color(red: 0.120, green: 0.070, blue: 0.115), Color(red: 0.080, green: 0.065, blue: 0.110)]
        case (.oceanMint, .light):
            return [Color(red: 0.885, green: 0.975, blue: 0.945), Color(red: 0.920, green: 0.970, blue: 0.975), Color(red: 0.895, green: 0.935, blue: 0.990)]
        case (.oceanMint, .dark):
            return [Color(red: 0.060, green: 0.165, blue: 0.155), Color(red: 0.055, green: 0.120, blue: 0.140), Color(red: 0.055, green: 0.085, blue: 0.125)]
        case (.skyBlue, .light):
            return [Color(red: 0.885, green: 0.935, blue: 0.995), Color(red: 0.915, green: 0.945, blue: 0.990), Color(red: 0.905, green: 0.925, blue: 0.995)]
        case (.skyBlue, .dark):
            return [Color(red: 0.075, green: 0.130, blue: 0.215), Color(red: 0.065, green: 0.105, blue: 0.175), Color(red: 0.060, green: 0.080, blue: 0.140)]
        case (.sageGreen, .light):
            return [Color(red: 0.900, green: 0.975, blue: 0.915), Color(red: 0.930, green: 0.970, blue: 0.935), Color(red: 0.915, green: 0.950, blue: 0.905)]
        case (.sageGreen, .dark):
            return [Color(red: 0.075, green: 0.165, blue: 0.110), Color(red: 0.065, green: 0.125, blue: 0.095), Color(red: 0.060, green: 0.095, blue: 0.080)]
        case (.lavender, .light):
            return [Color(red: 0.935, green: 0.905, blue: 0.995), Color(red: 0.950, green: 0.925, blue: 0.990), Color(red: 0.965, green: 0.910, blue: 0.965)]
        case (.lavender, .dark):
            return [Color(red: 0.140, green: 0.100, blue: 0.215), Color(red: 0.110, green: 0.085, blue: 0.175), Color(red: 0.080, green: 0.070, blue: 0.135)]
        case (.sunsetPeach, .light):
            return [Color(red: 0.995, green: 0.920, blue: 0.870), Color(red: 0.990, green: 0.935, blue: 0.905), Color(red: 0.975, green: 0.915, blue: 0.940)]
        case (.sunsetPeach, .dark):
            return [Color(red: 0.195, green: 0.110, blue: 0.080), Color(red: 0.145, green: 0.090, blue: 0.085), Color(red: 0.100, green: 0.070, blue: 0.095)]
        @unknown default:
            return [Color(.systemGroupedBackground)]
        }
    }
}

enum AppAppearanceMode: String, CaseIterable, Identifiable, Sendable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

@MainActor
@Observable
final class ThemeManager {
    private let defaults: UserDefaults
    private static let themeKey = "app_color_theme"
    private static let appearanceKey = "app_appearance_mode"

    var currentTheme: AppColorTheme {
        didSet {
            defaults.set(currentTheme.rawValue, forKey: Self.themeKey)
        }
    }

    var appearanceMode: AppAppearanceMode {
        didSet {
            defaults.set(appearanceMode.rawValue, forKey: Self.appearanceKey)
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let savedTheme = defaults.string(forKey: Self.themeKey)
        self.currentTheme = AppColorTheme(rawValue: savedTheme ?? "") ?? .oceanMint
        let savedAppearance = defaults.string(forKey: Self.appearanceKey)
        self.appearanceMode = AppAppearanceMode(rawValue: savedAppearance ?? "") ?? .system
    }

    func accentColor(for colorScheme: ColorScheme) -> Color {
        currentTheme.accentColor(for: colorScheme)
    }
}
