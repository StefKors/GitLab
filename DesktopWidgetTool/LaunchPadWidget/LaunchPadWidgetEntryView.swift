//
//  LaunchPadWidgetEntryView.swift
//  GitLab
//
//  Created by Stef Kors on 26/04/2024.
//

import SwiftUI
import WidgetKit

struct LaunchPadWidgetEntryView: View {
    var entry: Provider.Entry

    @Environment(\.widgetFamily) var family

    @ViewBuilder
    var body: some View {
        if !entry.isDatabaseAvailable {
            WidgetEmptyStateView(systemImage: "arrow.clockwise", title: "Open Merger to load your repositories")
        } else if entry.accounts.isEmpty {
            WidgetEmptyStateView(systemImage: "person.crop.circle.badge.plus", title: "Connect your first account")
        } else if entry.repos.isEmpty {
            WidgetEmptyStateView(systemImage: "folder", title: "No repositories yet")
        } else {
            switch family {
            case .systemSmall:
                SmallLaunchPadWidgetView(repos: entry.repos)

            default:
                MediumLaunchPadWidgetView(repos: entry.repos)
            }
        }
    }
}

#Preview {
    LaunchPadWidgetEntryView(entry: .preview)
}
