//
//  EmptyStateView.swift
//  GitLab
//

import SwiftUI

/// A calm, centered placeholder for lists that have nothing to show yet.
struct EmptyStateView<Actions: View>: View {
    let systemImage: String
    let title: LocalizedStringKey
    var message: LocalizedStringKey?
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 40, height: 40)
                .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)

            VStack(spacing: 4) {
                Text(title)
                    .font(.headline)
                if let message {
                    Text(message)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            actions
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 24)
        .accessibilityElement(children: .contain)
    }
}

extension EmptyStateView where Actions == EmptyView {
    init(systemImage: String, title: LocalizedStringKey, message: LocalizedStringKey? = nil) {
        self.init(systemImage: systemImage, title: title, message: message, actions: { EmptyView() })
    }
}

#Preview("All caught up") {
    EmptyStateView(systemImage: "checkmark", title: "All caught up", message: "Nothing is waiting on you.")
        .frame(width: 600)
}

#Preview("No accounts") {
    EmptyStateView(
        systemImage: "person.crop.circle.badge.plus",
        title: "Connect your first account",
        message: "Sign in to GitHub or GitLab to see your pull requests here."
    ) {
        Button("Get Started") {}
            .buttonStyle(.borderedProminent)
    }
    .frame(width: 600)
}
