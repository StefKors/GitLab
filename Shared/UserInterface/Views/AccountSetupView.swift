//
//  AccountSetupView.swift
//  GitLab
//

import SwiftUI

/// Provider switcher plus the matching sign-in form. Shared by the "Add account" sheet and onboarding.
struct AccountSetupView: View {
    var onComplete: () -> Void = {}
    @State private var provider: GitProvider = .GitHub

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Picker("Provider", selection: $provider) {
                Text("GitHub").tag(GitProvider.GitHub)
                Text("GitLab").tag(GitProvider.GitLab)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()

            switch provider {
            case .GitHub:
                GitHubAccountView(onComplete: onComplete)
            case .GitLab:
                GitLabAccountView(onComplete: onComplete)
            }
        }
    }
}

/// Inline error row used by the account forms.
struct AccountFormError: View {
    let message: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
                .accessibilityHidden(true)
            Text(message)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.callout)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.red.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Caption above a text field. Keeps forms aligned without relying on Form's grouped chrome.
struct AccountFormField<Content: View>: View {
    let label: LocalizedStringKey
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.callout.weight(.medium))
            content
        }
    }
}

func copyToPasteboard(_ string: String) {
#if os(macOS)
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(string, forType: .string)
#else
    UIPasteboard.general.string = string
#endif
}

#Preview {
    AccountSetupView()
        .padding(24)
        .frame(width: 440)
        .previewEnvironment()
}
