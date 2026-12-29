//
//  MergeRequestWidgetEntryView.swift
//  GitLab
//
//  Created by Stef Kors on 26/04/2024.
//

import SwiftUI
import WidgetKit

struct MergeRequestWidgetEntryView: View {
    var entry: Provider.Entry

    @Environment(\.widgetFamily) private var family

    @ViewBuilder
    var body: some View {
        if !entry.isDatabaseAvailable {
            WidgetEmptyStateView(systemImage: "arrow.clockwise", title: "Open Merger to load your merge requests")
        } else if entry.accounts.isEmpty {
            WidgetEmptyStateView(systemImage: "person.crop.circle.badge.plus", title: "Connect your first account")
        } else if entry.mergeRequests.isEmpty {
            WidgetEmptyStateView(systemImage: "checkmark", title: "All caught up")
        } else {
            switch family {
            case .systemSmall, .systemMedium:
                MediumMergeRequestWidgetInterface(
                    mergeRequests: entry.mergeRequests,
                    accounts: entry.accounts,
                    selectedView: entry.selectedView
                )
            case .systemLarge:
                LargeMergeRequestWidgetInterface(
                    mergeRequests: entry.mergeRequests,
                    accounts: entry.accounts,
                    selectedView: entry.selectedView
                )
            default:
                ExtraLargeMergeRequestWidgetInterface(
                    mergeRequests: entry.mergeRequests,
                    accounts: entry.accounts,
                    selectedView: entry.selectedView
                )
            }
        }
    }
}

/// Icon and total count, shortened to just the number when the full title doesn't fit
struct MergeRequestWidgetHeader: View {
    let count: Int
    let selectedView: QueryType

    private var icon: Image {
        selectedView == .reviewRequestedMergeRequests ? Image(.mergeRequest) : Image(.branch)
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 6) {
                Text(icon)
                if selectedView == .reviewRequestedMergeRequests {
                    PluralWidgetTitle(count: count)
                } else {
                    Text("^[\(count) merge requests](inflect: true)")
                }
            }

            HStack(alignment: .center, spacing: 6) {
                Text(icon)
                Text(count.description)
            }
        }
        .lineLimit(1)
    }
}

/// Shows as many merge requests as fit in the height of the widget
struct MergeRequestWidgetList: View {
    nonisolated static let maxRows = 9

    let mergeRequests: [UniversalMergeRequest]
    let accounts: [Account]
    let selectedView: QueryType

    var body: some View {
        ViewThatFits(in: .vertical) {
            ForEach((1...Self.maxRows).reversed(), id: \.self) { count in
                MergeRequestList(
                    mergeRequests: Array(mergeRequests.prefix(count)),
                    accounts: accounts,
                    selectedView: selectedView
                )
            }
        }
    }
}

/// Compact version of `EmptyStateView` that fits the smallest widget
struct WidgetEmptyStateView: View {
    let systemImage: String
    let title: LocalizedStringKey

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 40, height: 40)
                .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)

            Text(title)
                .font(.headline)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#Preview {
    MergeRequestWidgetEntryView(entry: .preview)
}
