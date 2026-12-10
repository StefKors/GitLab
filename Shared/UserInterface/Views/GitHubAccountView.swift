//
//  GitHubAccountView.swift
//  GitLab
//
//  Created by Stef Kors on 31/10/2024.
//

import SwiftUI
import SQLiteData

private enum SubmitState {
    case readyToSubmit
    case validating
    case success(token: String)
    case failed
}

struct GitHubAccountView: View {
    @Dependency(\.defaultDatabase) private var database
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var accountSlotStore: AccountSlotStore
    @EnvironmentObject private var noticeState: NoticeState
    @FetchAll(Account.order(by: { $0.createdAt.desc() })) private var accounts: [Account]

    @State private var token: String = ""
    @State private var instance: String = "https://api.github.com"

    @State private var state: SubmitState = .readyToSubmit
    @State private var oauthToken: GitHubOAuthToken?
    @State private var deviceCode: GitHubDeviceFlow.DeviceCode?
    @State private var signInTask: Task<Void, Never>?
    @State private var signInError: String?
    @Environment(\.openURL) private var openURL

    private var isDotCom: Bool {
        guard let host = URL(string: instance)?.host?.lowercased() else { return false }
        return host == "github.com" || host == "api.github.com"
    }

//    var tokenInformation: AccessToken? {
//        if case .success(let token) = state {
//            return token
//        }
//
//        return nil
//    }

    private var enableButton: Bool {
        token.isEmpty || instance.isEmpty
    }

    var body: some View {
        Section {
            if isDotCom {
                signInRow
            }

            TextField("GitHub Token", text: $token, prompt: Text("Enter token here..."))
                .onChange(of: token, initial: false) { _, newValue in
                    // Editing the token by hand discards the OAuth session
                    if oauthToken?.accessToken != newValue {
                        oauthToken = nil
                        state = .readyToSubmit
                    }
                }

            TextField("Base URL", text: $instance, prompt: Text("https://www.gitlab.com"))
                .onChange(of: instance, initial: false) { _, _ in
                    state = .readyToSubmit
                }

//            TokenInformationView(token: tokenInformation)

        } header: {
            Text("Account").bold()

            Text("Create a classic read-only GitHub [access-token](https://github.com/settings/tokens) that the app can use to query the API with. You need at least repo, workflow, org, and user permissions.")
                .foregroundStyle(.secondary)
        } footer: {
            Button("Close") {
                signInTask?.cancel()
                dismiss()
            }

            switch state {
            case .readyToSubmit:
                Button(action: handleSubmit, label: {
                    Text("Submit")
                })
                .buttonStyle(.borderedProminent)
                .disabled(enableButton)
            case .validating:
                Button(action: {}, label: {
                    Text("Validating...")
                })
                .buttonStyle(.bordered)
                .disabled(true)
            case .success:
                Button(action: handleSave, label: {
                    Text("Save")
                })
                .buttonStyle(.borderedProminent)
            case .failed:
                Button(role: .destructive, action: handleSubmit, label: {
                    Text("Failed")
                })
            }
        }
    }

    @ViewBuilder
    private var signInRow: some View {
        if let deviceCode {
            LabeledContent("Enter this code on GitHub") {
                HStack {
                    Text(deviceCode.userCode)
                        .font(.system(.title3, design: .monospaced).bold())
                        .textSelection(.enabled)
                    Button("Open GitHub") { openURL(deviceCode.verificationURI) }
                    Button("Cancel") { cancelSignIn() }
                }
            }
        } else {
            LabeledContent("Sign in") {
                Button("Sign in with GitHub", action: startSignIn)
            }
        }
        if let signInError {
            Text(signInError).foregroundStyle(.red)
        }
    }

    private func startSignIn() {
        signInError = nil
        signInTask?.cancel()
        signInTask = Task {
            do {
                let code = try await GitHubDeviceFlow.requestCode()
                deviceCode = code
                openURL(code.verificationURI)
                let result = try await GitHubDeviceFlow.pollForToken(code)
                oauthToken = result
                token = result.accessToken
                deviceCode = nil
                state = .success(token: result.accessToken)
            } catch is CancellationError {
                deviceCode = nil
            } catch {
                deviceCode = nil
                signInError = error.localizedDescription
            }
        }
    }

    private func cancelSignIn() {
        signInTask?.cancel()
        deviceCode = nil
    }

    func handleSubmit() {
        Task {
            withAnimation {
                self.state = .validating
            }

            if !token.isEmpty {
                withAnimation {
                    self.state = .success(token: token)
                }
            } else {
                withAnimation {
                    self.state = .failed
                }
            }

//            if let validatedToken = await NetworkManager.shared.validateToken(instance: instance, token: token) {
//                withAnimation {
//                    self.state = .success(token: validatedToken)
//                }
//            } else {
//                withAnimation {
//                    self.state = .failed
//                }
//            }
        }
    }

    func handleSave() {
        guard accountSlotStore.canAddAccount(currentCount: accounts.count) else {
            noticeState.addNotice(
                notice: NoticeMessage(
                    label: "You have reached the free account limit. Buy another account slot to add more accounts.",
                    type: .error
                )
            )
            return
        }

        addAccount(token: token, instance: instance, oauth: oauthToken)
        dismiss()
    }

    func addAccount(token: String, instance: String, oauth: GitHubOAuthToken?) {
        Task {
            do {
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
            } catch {
                print("[Add GitHub Account] Failed to add account: \(error.localizedDescription)")
                noticeState.addNotice(
                    notice: NoticeMessage(
                        label: "[Add GitHub Account] \(error.localizedDescription)",
                        type: .error
                    )
                )
            }
        }
    }
}

#Preview {
    Form {
        GitHubAccountView()
    }
    .scenePadding()
    .formStyle(.grouped)
    .textFieldStyle(RoundedBorderTextFieldStyle())
}
