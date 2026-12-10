//
//  GitHubAccountView.swift
//  GitLab
//
//  Created by Stef Kors on 31/10/2024.
//

import SwiftUI
import SQLiteData

struct GitHubAccountView: View {
    var onComplete: () -> Void = {}

    @Dependency(\.defaultDatabase) private var database
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var accountSlotStore: AccountSlotStore
    @EnvironmentObject private var noticeState: NoticeState
    @FetchAll(Account.order(by: { $0.createdAt.desc() })) private var accounts: [Account]

    private enum Phase: Equatable {
        case idle
        case requestingCode
        case awaitingApproval(GitHubDeviceFlow.DeviceCode)
        case saving
        case failed(String)
    }

    @State private var phase: Phase = .idle
    @State private var signInTask: Task<Void, Never>?
    @State private var didCopyCode = false

    @State private var showsManualEntry = false
    @State private var token = ""
    @State private var instance = "https://github.com"

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            switch phase {
            case .idle, .failed:
                signInPrompt
            case .requestingCode:
                progress("Contacting GitHub…")
            case .awaitingApproval(let code):
                approval(code)
            case .saving:
                progress("Adding account…")
            }

            if case .failed(let message) = phase {
                AccountFormError(message: message)
            }

            if canEdit {
                manualEntry
            }
        }
        .animation(.snappy(duration: 0.25), value: phase)
        .onDisappear { signInTask?.cancel() }
    }

    private var canEdit: Bool {
        switch phase {
        case .idle, .failed: true
        default: false
        }
    }

    // MARK: Sign in

    private var signInPrompt: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: startSignIn) {
                HStack(spacing: 8) {
                    GitProviderView(provider: .GitHub)
                        .frame(width: 18, height: 18)
                    Text("Continue with GitHub")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)

            Text("Merger opens github.com in your browser and asks for a short code. It only reads your pull requests, reviews and CI status.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func progress(_ label: LocalizedStringKey) -> some View {
        HStack(spacing: 10) {
            ProgressView().controlSize(.small)
            Text(label).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }

    private func approval(_ code: GitHubDeviceFlow.DeviceCode) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Enter this code on GitHub")
                .font(.headline)

            HStack(spacing: 6) {
                ForEach(Array(code.userCode.enumerated()), id: \.offset) { _, character in
                    if character == "-" {
                        Text("–")
                            .font(.title2)
                            .foregroundStyle(.tertiary)
                    } else {
                        Text(String(character))
                            .font(.system(size: 24, weight: .semibold, design: .monospaced))
                            .frame(width: 32, height: 42)
                            .background(.quaternary.opacity(0.7), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
                Spacer(minLength: 8)
                Button(didCopyCode ? "Copied" : "Copy") {
                    copyToPasteboard(code.userCode)
                    didCopyCode = true
                }
                .controlSize(.small)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Sign-in code \(code.userCode)")

            HStack(spacing: 10) {
                Button("Open GitHub") { openURL(code.verificationURI) }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                Button("Cancel", action: cancelSignIn)
                    .keyboardShortcut(.cancelAction)
            }

            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Waiting for you to approve in the browser…")
                    .foregroundStyle(.secondary)
            }
            .font(.callout)
        }
    }

    private func startSignIn() {
        signInTask?.cancel()
        didCopyCode = false
        phase = .requestingCode

        signInTask = Task {
            do {
                let code = try await GitHubDeviceFlow.requestCode()
                copyToPasteboard(code.userCode)
                didCopyCode = true
                phase = .awaitingApproval(code)
                openURL(code.verificationURI)

                let result = try await GitHubDeviceFlow.pollForToken(code)
                phase = .saving
                try await save(token: result.accessToken, instance: "https://github.com", oauth: result)
            } catch is CancellationError {
                phase = .idle
            } catch {
                phase = .failed(error.localizedDescription)
            }
        }
    }

    private func cancelSignIn() {
        signInTask?.cancel()
        phase = .idle
    }

    // MARK: Manual token / Enterprise

    private var manualEntry: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(.snappy(duration: 0.25)) { showsManualEntry.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .rotationEffect(.degrees(showsManualEntry ? 90 : 0))
                        .frame(width: 10)
                    Text("Use an access token or GitHub Enterprise")
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(showsManualEntry ? "Expanded" : "Collapsed")

            if showsManualEntry {
                VStack(alignment: .leading, spacing: 12) {
                    AccountFormField(label: "Access token") {
                        SecureField("Access token", text: $token, prompt: Text("ghp_…"))
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                    }

                    AccountFormField(label: "GitHub URL") {
                        TextField("GitHub URL", text: $instance, prompt: Text("https://github.com"))
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .autocorrectionDisabled()
                    }

                    Text("Create a [classic token](https://github.com/settings/tokens) with the repo, read:org and user scopes. For GitHub Enterprise Server, enter your server's URL.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Button("Add Account") {
                        Task { await saveManualAccount() }
                    }
                    .disabled(token.isEmpty || instance.isEmpty)
                }
                .transition(.opacity)
            }
        }
    }

    private func saveManualAccount() async {
        phase = .saving
        do {
            try await save(token: token.trimmingCharacters(in: .whitespacesAndNewlines), instance: instance, oauth: nil)
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    // MARK: Persistence

    @MainActor
    private func save(token: String, instance: String, oauth: GitHubOAuthToken?) async throws {
        guard accountSlotStore.canAddAccount(currentCount: accounts.count) else {
            throw AccountSetupError.limitReached
        }
        try await database.write { db in
            try Account.insert(
                Account(
                    token: token,
                    instance: instance,
                    provider: .GitHub,
                    refreshToken: oauth?.refreshToken,
                    tokenExpiresAt: oauth?.accessTokenExpiresAt,
                    refreshTokenExpiresAt: oauth?.refreshTokenExpiresAt
                )
            )
            .execute(db)
        }
        onComplete()
    }
}

enum AccountSetupError: LocalizedError {
    case limitReached

    var errorDescription: String? {
        switch self {
        case .limitReached:
            "You have reached the free account limit. Unlock another account slot in Settings to add more."
        }
    }
}

#Preview {
    GitHubAccountView()
        .padding(24)
        .frame(width: 440)
        .previewEnvironment()
}
