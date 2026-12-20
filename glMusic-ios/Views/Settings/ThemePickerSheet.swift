//
//  ThemePickerSheet.swift
//  glMusic-ios
//
//  Created by go love on 12/12/26.
//

import SwiftUI

struct ThemePickerSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ThemePickerContentView()
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("完成") {
                            dismiss()
                        }
                        .fontWeight(.semibold)
                    }
                }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(.ultraThinMaterial)
    }
}

struct ThemePickerContentView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(ThemeManager.self) private var themeManager

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        @Bindable var theme = themeManager

        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("外观模式")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)

                    Picker("外观模式", selection: $theme.appearanceMode) {
                        ForEach(AppAppearanceMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text("清新配色主题")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)

                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(AppColorTheme.allCases) { item in
                            ThemePreviewCard(
                                theme: item,
                                isSelected: themeManager.currentTheme == item,
                                colorScheme: colorScheme
                            ) {
                                UISelectionFeedbackGenerator().selectionChanged()
                                withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                                    themeManager.currentTheme = item
                                }
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
        .background { AppPageBackground() }
        .navigationTitle("主题与外观")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ThemePreviewCard: View {
    let theme: AppColorTheme
    let isSelected: Bool
    let colorScheme: ColorScheme
    let action: () -> Void

    private var accent: Color {
        theme.accentColor(for: colorScheme)
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                ZStack(alignment: .topTrailing) {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: theme.backgroundGradientColors(for: colorScheme),
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(height: 62)
                        .overlay(alignment: .leading) {
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(
                                        LinearGradient(
                                            colors: theme.previewColors,
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .frame(width: 28, height: 28)
                                    .shadow(color: accent.opacity(0.35), radius: 5, y: 2)

                                VStack(alignment: .leading, spacing: 4) {
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(accent.opacity(0.85))
                                        .frame(width: 44, height: 6)
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(Color.secondary.opacity(0.28))
                                        .frame(width: 62, height: 5)
                                }
                            }
                            .padding(.horizontal, 12)
                        }
                        .overlay {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.6)
                        }

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.subheadline.bold())
                            .foregroundStyle(accent)
                            .background(Circle().fill(Color(.systemBackground)))
                            .padding(6)
                    }
                }

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(theme.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text(theme.subtitle)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
            }
            .padding(10)
            .frostedBackground(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(isSelected ? accent : Color.primary.opacity(0.06), lineWidth: isSelected ? 1.8 : 0.6)
            )
            .shadow(color: isSelected ? accent.opacity(0.14) : .black.opacity(0.04), radius: 8, y: 3)
        }
        .buttonStyle(.plain)
    }
}
