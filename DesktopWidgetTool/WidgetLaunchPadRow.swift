//
//  WidgetLaunchPadRow.swift
//  GitLab
//
//  Created by Stef Kors on 26/04/2024.
//

import SwiftUI

/// Launchpad items that wrap onto new rows when they run out of width
struct WidgetLaunchPadRow: View {
    let repos: [LaunchpadRepo]
    let length: Int
    var body: some View {
        WrappingHStack(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
            ForEach(repos.prefix(length), id: \.id) { repo in
                WidgetLaunchpadItem(model: .init(repo: repo))
            }
        }
    }
}

/// `LaunchpadItem` for widgets, where only links are interactive
private struct WidgetLaunchpadItem: View {
    let model: LaunchpadItemModel

    var body: some View {
        Link(destination: model.repo.url) {
            HStack {
                LaunchpadItemContent(model: model)

                GroupBox {
                    Image(systemName: "arrow.up.forward")
                }
            }
            .lineLimit(1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(model.displayName)
    }
}

#Preview {
    WidgetLaunchPadRow(repos: [.preview, .preview2, .preview3], length: 4)
}
