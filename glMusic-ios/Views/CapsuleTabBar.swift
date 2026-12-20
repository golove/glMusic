//
//  CapsuleTabBar.swift
//  glMusic-ios
//
//  Created by go love on 12/10/26.
//

import SwiftUI

struct CapsuleTabBar: View {
    let tabs: [String]
    @Binding var selection: Int
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 2) {
            ForEach(tabs.indices, id: \.self) { index in
                let isSelected = selection == index

                Button {
                    guard selection != index else { return }
                    selection = index
                } label: {
                    Text(tabs[index])
                        .font(.system(size: 14, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? Color(.systemBackground) : Color.primary.opacity(0.76))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(Color.primary.opacity(0.88))
                                    .shadow(color: .black.opacity(0.14), radius: 5, y: 2)
                                    .matchedGeometryEffect(id: "selector", in: namespace)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .animation(.snappy(duration: 0.26, extraBounce: 0), value: selection)
        .sensoryFeedback(.selection, trigger: selection)
        .padding(4)
        .background {
            Capsule()
                .fill(.ultraThinMaterial)
                .overlay(
                    Capsule().strokeBorder(Color.white.opacity(0.28), lineWidth: 0.8)
                )
                .overlay(
                    Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.6)
                )
                .shadow(color: .black.opacity(0.08), radius: 10, y: 4)
        }
    }
}

#Preview {
    @Previewable @State var selection = 0

    let tabs = ["为你推荐", "新歌", "歌单", "排行榜"]

    CapsuleTabBar(
        tabs: tabs,
        selection: $selection
    )
    .padding()
}
