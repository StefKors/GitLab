//
//  GitLabOAuth.swift
//  GitLab
//

import CryptoKit
import Foundation

/// GitLab OAuth: authorization code flow with PKCE, so no client secret ships in the app.
/// https://docs.gitlab.com/api/oauth2/#authorization-code-with-proof-key-for-code-exchange-pkce
enum GitLabOAuth {
    /// Application ID of the Merger application registered on gitlab.com (public, non-confidential).
    static let clientID = "8163b9236eb348b8c83c53b7690f9a8a55e25efa53b7b796a65cc0ae18701ed3"
    static let callbackScheme = "mergerequests"
    static let redirectURI = "mergerequests://oauth/callback"
    static let scope = "read_api"

    /// OAuth is only set up for gitlab.com: self-managed instances need their own registered application.
    static func supportsOAuth(instance: String) -> Bool {
        guard let host = URL(string: instance.contains("://") ? instance : "https://\(instance)")?.host?.lowercased() else {
            return false
        }
        return host == "gitlab.com" || host == "www.gitlab.com"
    }

    static func tokenEndpoint(for instance: String) -> URL {
        URL(string: "\(baseURL(for: instance))/oauth/token")!
    }

    static func baseURL(for instance: String) -> String {
        supportsOAuth(instance: instance) ? "https://gitlab.com" : instance.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    /// One authorization attempt: the secrets that must survive the browser round trip.
    struct Session: Equatable, Sendable {
        let state: String
        let codeVerifier: String

        init(state: String = Session.randomString(), codeVerifier: String = Session.randomString(byteCount: 48)) {
            self.state = state
            self.codeVerifier = codeVerifier
        }

        /// BASE64URL(SHA256(verifier)) without padding.
        var codeChallenge: String {
            Data(SHA256.hash(data: Data(codeVerifier.utf8))).base64URLEncodedString()
        }

        static func randomString(byteCount: Int = 32) -> String {
            var bytes = [UInt8](repeating: 0, count: byteCount)
            let status = SecRandomCopyBytes(kSecRandomDefault, byteCount, &bytes)
            precondition(status == errSecSuccess, "Secure random generation failed")
            return Data(bytes).base64URLEncodedString()
        }

        var authorizationURL: URL {
            var components = URLComponents(string: "https://gitlab.com/oauth/authorize")!
            components.queryItems = [
                URLQueryItem(name: "client_id", value: GitLabOAuth.clientID),
                URLQueryItem(name: "redirect_uri", value: GitLabOAuth.redirectURI),
                URLQueryItem(name: "response_type", value: "code"),
                URLQueryItem(name: "state", value: state),
                URLQueryItem(name: "scope", value: GitLabOAuth.scope),
                URLQueryItem(name: "code_challenge", value: codeChallenge),
                URLQueryItem(name: "code_challenge_method", value: "S256")
            ]
            return components.url!
        }

        /// Validates the redirect and extracts the authorization code.
        func authorizationCode(from callback: URL) throws -> String {
            let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
            func value(_ name: String) -> String? { items.first { $0.name == name }?.value }

            if let error = value("error") {
                if error == "access_denied" { throw OAuthError.denied }
                throw OAuthError.server(value("error_description") ?? error)
            }
            guard value("state") == state else {
                throw OAuthError.server("the sign-in response did not match the request. Try again.")
            }
            guard let code = value("code"), !code.isEmpty else {
                throw OAuthError.server("no authorization code was returned.")
            }
            return code
        }
    }

    static func exchange(
        code: String,
        session: Session,
        transport: OAuthTransport = GitHubOAuth.urlSessionTransport,
        now: @Sendable () -> Date = { Date.now }
    ) async throws -> OAuthToken {
        let data = try await GitHubOAuth.postForm(tokenEndpoint(for: "https://gitlab.com"), [
            "client_id": clientID,
            "code": code,
            "grant_type": "authorization_code",
            "redirect_uri": redirectURI,
            "code_verifier": session.codeVerifier
        ], transport: transport)

        guard let response = try? JSONDecoder().decode(OAuthTokenResponse.self, from: data) else {
            throw OAuthError.server("unexpected response from GitLab.")
        }
        guard let token = response.token(now: now()) else {
            throw OAuthError.server(response.errorDescription ?? response.error ?? "unknown error")
        }
        return token
    }
}

extension Data {
    func base64URLEncodedString() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
