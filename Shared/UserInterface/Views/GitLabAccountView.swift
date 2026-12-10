//
//  GitLabAccountView.swift
//  GitLab
//
//  Created by Stef Kors on 30/10/2024.
//

import SwiftUI
import SQLiteData

struct GitLabAccountView: View {
    var onComplete: () -> Void = {}

    @Dependency(\.defaultDatabase) private var database
    @EnvironmentObject private var accountSlotStore: AccountSlotStore
    @FetchAll(Account.order(by: { $0.createdAt.desc() })) private var accounts: [Account]

    private enum Phase: Equatable {
        case idle
        case validating
        case failed(String)
    }

    @State private var phase: Phase = .idle
    @State private var token = ""
    @State private var instance = "https://gitlab.com"

    private var isBusy: Bool { phase == .validating }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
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

            Text("Create a read-only [access token](https://gitlab.com/-/user_settings/personal_access_tokens/legacy/new) and paste it here. Self-hosted? Enter your instance's URL.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if case .failed(let message) = phase {
                AccountFormError(message: message)
            }

            Button(action: submit) {
                HStack(spacing: 8) {
                    if isBusy { ProgressView().controlSize(.small) }
                    Text(isBusy ? "Checking token…" : "Add Account")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .disabled(token.isEmpty || instance.isEmpty || isBusy)
        }
        .animation(.snappy(duration: 0.25), value: phase)
        .onChange(of: token) { if case .failed = phase { phase = .idle } }
        .onChange(of: instance) { if case .failed = phase { phase = .idle } }
    }

    private func submit() {
        let token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        let instance = instance.trimmingCharacters(in: .whitespacesAndNewlines)
        phase = .validating

        Task { @MainActor in
            guard accountSlotStore.canAddAccount(currentCount: accounts.count) else {
                phase = .failed(AccountSetupError.limitReached.localizedDescription)
                return
            }
            guard await NetworkManagerGitLab.shared.validateToken(instance: instance, token: token) != nil else {
                phase = .failed("GitLab didn't accept that token. Check the token and the URL, then try again.")
                return
            }
            do {
                try await database.write { db in
                    try Account.insert(Account(token: token, instance: instance, provider: .GitLab))
                        .execute(db)
                }
                onComplete()
            } catch {
                phase = .failed(error.localizedDescription)
            }
        }
    }
}

#Preview {
    GitLabAccountView()
        .padding(24)
        .frame(width: 440)
        .previewEnvironment()
}
