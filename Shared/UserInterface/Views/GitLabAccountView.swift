//
//  GitLabAccountView.swift
//  GitLab
//
//  Created by Stef Kors on 30/10/2024.
//

import AuthenticationServices
import SwiftUI
import SQLiteData

struct GitLabAccountView: View {
    var onComplete: () -> Void = {}

    @Dependency(\.defaultDatabase) private var database
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @EnvironmentObject private var accountSlotStore: AccountSlotStore
    @FetchAll(Account.order(by: { $0.createdAt.desc() })) private var accounts: [Account]

    private enum Phase: Equatable {
        case idle
        case authorizing
        case validating
        case failed(String)
    }

    @State private var phase: Phase = .idle
    @State private var showsManualEntry = false
    @State private var token = ""
    @State private var instance = "https://gitlab.com"

    private var isBusy: Bool { phase == .authorizing || phase == .validating }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                Button(action: signIn) {
                    HStack(spacing: 8) {
                        if phase == .authorizing {
                            ProgressView().controlSize(.small)
                        } else {
                            GitProviderView(provider: .GitLab)
                                .frame(width: 18, height: 18)
                        }
                        Text(phase == .authorizing ? "Waiting for GitLab…" : "Continue with GitLab")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .disabled(isBusy)

                Text("Merger opens gitlab.com in a secure browser sheet and asks for read-only access to your merge requests and CI status.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if case .failed(let message) = phase {
                AccountFormError(message: message)
            }

            manualEntry
        }
        .animation(.snappy(duration: 0.25), value: phase)
        .onChange(of: token) { if case .failed = phase { phase = .idle } }
        .onChange(of: instance) { if case .failed = phase { phase = .idle } }
    }

    // MARK: OAuth

    private func signIn() {
        phase = .authorizing
        Task { @MainActor in
            do {
                let session = GitLabOAuth.Session()
                let callback = try await webAuthenticationSession.authenticate(
                    using: session.authorizationURL,
                    callbackURLScheme: GitLabOAuth.callbackScheme
                )
                let code = try session.authorizationCode(from: callback)
                let oauthToken = try await GitLabOAuth.exchange(code: code, session: session)
                try await save(token: oauthToken.accessToken, instance: "https://gitlab.com", oauth: oauthToken)
            } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
                phase = .idle
            } catch is CancellationError {
                phase = .idle
            } catch {
                phase = .failed(error.localizedDescription)
            }
        }
    }

    // MARK: Manual token / self-managed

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
                    Text("Use an access token or a self-managed instance")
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
                        SecureField("Access token", text: $token, prompt: Text("glpat-…"))
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                    }

                    AccountFormField(label: "GitLab URL") {
                        TextField("GitLab URL", text: $instance, prompt: Text("https://gitlab.com"))
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .autocorrectionDisabled()
                    }

                    Text("Create a read-only [access token](https://gitlab.com/-/user_settings/personal_access_tokens/legacy/new) and paste it here. Self-managed instances sign in with a token.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Button(action: submitToken) {
                        HStack(spacing: 8) {
                            if phase == .validating { ProgressView().controlSize(.small) }
                            Text(phase == .validating ? "Checking token…" : "Add Account")
                        }
                    }
                    .disabled(token.isEmpty || instance.isEmpty || isBusy)
                }
                .transition(.opacity)
            }
        }
    }

    private func submitToken() {
        let token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        let instance = instance.trimmingCharacters(in: .whitespacesAndNewlines)
        phase = .validating

        Task { @MainActor in
            guard await NetworkManagerGitLab.shared.validateToken(instance: instance, token: token) else {
                phase = .failed("GitLab didn't accept that token. Check the token and the URL, then try again.")
                return
            }
            do {
                try await save(token: token, instance: instance, oauth: nil)
            } catch {
                phase = .failed(error.localizedDescription)
            }
        }
    }

    // MARK: Persistence

    @MainActor
    private func save(token: String, instance: String, oauth: OAuthToken?) async throws {
        guard accountSlotStore.canAddAccount(currentCount: accounts.count) else {
            throw AccountSetupError.limitReached
        }
        try await database.write { db in
            try Account.insert(
                Account(
                    token: token,
                    instance: instance,
                    provider: .GitLab,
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

#Preview {
    GitLabAccountView()
        .padding(24)
        .frame(width: 440)
        .previewEnvironment()
}
