//
//  GitHubOAuth.swift
//  GitLab
//

import Foundation
import OSLog
import SQLiteData

// MARK: - Token

/// The result of a successful OAuth sign-in or refresh (GitHub or GitLab).
struct OAuthToken: Equatable, Sendable {
    let accessToken: String
    /// `nil` when the OAuth app issues non-expiring tokens (or on GitHub Enterprise Server without expiring token support).
    let refreshToken: String?
    let accessTokenExpiresAt: Date?
    let refreshTokenExpiresAt: Date?
}

/// Wire format of `POST https://github.com/login/oauth/access_token`.
struct OAuthTokenResponse: Decodable {
    let accessToken: String?
    let refreshToken: String?
    let expiresIn: Int?
    let refreshTokenExpiresIn: Int?
    let error: String?
    let errorDescription: String?
    let interval: Int?

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case expiresIn = "expires_in"
        case refreshTokenExpiresIn = "refresh_token_expires_in"
        case error
        case errorDescription = "error_description"
        case interval
    }

    func token(now: Date) -> OAuthToken? {
        guard let accessToken, !accessToken.isEmpty else { return nil }
        return OAuthToken(
            accessToken: accessToken,
            refreshToken: refreshToken,
            accessTokenExpiresAt: expiresIn.map { now.addingTimeInterval(TimeInterval($0)) },
            refreshTokenExpiresAt: refreshTokenExpiresIn.map { now.addingTimeInterval(TimeInterval($0)) }
        )
    }
}

// MARK: - Errors

enum OAuthError: LocalizedError, Equatable {
    case expired
    case denied
    case reauthenticationRequired
    /// The provider answered with a 5xx (outage, "no healthy upstream", ...). Safe to retry.
    case unavailable(statusCode: Int)
    case server(String)

    var errorDescription: String? {
        switch self {
        case .expired:
            return "The sign-in code expired. Try again."
        case .denied:
            return "Sign-in was cancelled on GitHub."
        case .reauthenticationRequired:
            return "Your session expired. Remove the account and sign in again."
        case .unavailable(let statusCode):
            return "The server is temporarily unavailable (HTTP \(statusCode)). Try again in a few minutes."
        case .server(let message):
            return "Sign-in failed: \(message)"
        }
    }
}

// MARK: - Transport

/// Sends a request and returns the response body. Injectable so the OAuth logic is testable without the network.
typealias OAuthTransport = @Sendable (URLRequest) async throws -> Data

enum GitHubOAuth {
    /// Public client ID of the Merger OAuth app (client IDs are not secret).
    /// The app uses the device flow, which needs no client secret, so no secret is shipped in the binary.
    static let clientID = "Ov23ctlEbzx33gnlyBwb"
    /// `offline_access` opts in to expiring access tokens + refresh tokens, even if the app is not configured for them.
    static let scope = "repo read:org offline_access"

    static let tokenEndpoint = URL(string: "https://github.com/login/oauth/access_token")!
    static let deviceCodeEndpoint = URL(string: "https://github.com/login/device/code")!

    static let urlSessionTransport: OAuthTransport = { request in
        let (data, response) = try await URLSession.shared.data(for: request)
        if let status = (response as? HTTPURLResponse)?.statusCode, status >= 500 {
            throw OAuthError.unavailable(statusCode: status)
        }
        return data
    }

    static func postForm(
        _ url: URL,
        _ form: [String: String],
        transport: OAuthTransport
    ) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var components = URLComponents()
        components.queryItems = form.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        request.httpBody = components.percentEncodedQuery?.data(using: .utf8)
        return try await transport(request)
    }
}

// MARK: - Device flow

/// GitHub OAuth device flow: https://docs.github.com/en/apps/oauth-apps/building-oauth-apps/authorizing-oauth-apps#device-flow
/// Needs no redirect server and no client secret.
enum GitHubDeviceFlow {
    struct DeviceCode: Decodable, Equatable, Sendable {
        let deviceCode: String
        let userCode: String
        let verificationURI: URL
        let expiresIn: Int
        let interval: Int

        enum CodingKeys: String, CodingKey {
            case deviceCode = "device_code"
            case userCode = "user_code"
            case verificationURI = "verification_uri"
            case expiresIn = "expires_in"
            case interval
        }
    }

    static func requestCode(transport: OAuthTransport = GitHubOAuth.urlSessionTransport) async throws -> DeviceCode {
        let data = try await GitHubOAuth.postForm(
            GitHubOAuth.deviceCodeEndpoint,
            ["client_id": GitHubOAuth.clientID, "scope": GitHubOAuth.scope],
            transport: transport
        )
        do {
            return try JSONDecoder().decode(DeviceCode.self, from: data)
        } catch {
            throw OAuthError.server(serverMessage(in: data) ?? "unexpected response")
        }
    }

    /// Polls until the user authorizes, denies, or the code expires. Respects task cancellation.
    static func pollForToken(
        _ code: DeviceCode,
        transport: OAuthTransport = GitHubOAuth.urlSessionTransport,
        sleep: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        now: @Sendable () -> Date = { Date.now }
    ) async throws -> OAuthToken {
        var interval = max(code.interval, 1)
        let deadline = now().addingTimeInterval(TimeInterval(code.expiresIn))

        while now() < deadline {
            try await sleep(.seconds(interval))
            let data: Data
            do {
                data = try await GitHubOAuth.postForm(GitHubOAuth.tokenEndpoint, [
                    "client_id": GitHubOAuth.clientID,
                    "device_code": code.deviceCode,
                    "grant_type": "urn:ietf:params:oauth:grant-type:device_code"
                ], transport: transport)
            } catch OAuthError.unavailable {
                continue // transient outage: keep polling until the code expires
            }
            guard let response = try? JSONDecoder().decode(OAuthTokenResponse.self, from: data) else {
                continue // non-JSON body (proxy error page): treat as transient
            }

            if let token = response.token(now: now()) {
                return token
            }
            switch response.error {
            case "authorization_pending":
                continue
            case "slow_down":
                interval = response.interval ?? interval + 5
            case "expired_token":
                throw OAuthError.expired
            case "access_denied":
                throw OAuthError.denied
            default:
                throw OAuthError.server(response.errorDescription ?? response.error ?? "unknown error")
            }
        }
        throw OAuthError.expired
    }

    private static func serverMessage(in data: Data) -> String? {
        (try? JSONDecoder().decode(OAuthTokenResponse.self, from: data)).flatMap { $0.errorDescription ?? $0.error }
    }
}

// MARK: - Token refresh

/// Keeps GitHub OAuth access tokens fresh.
///
/// Refresh tokens are single use: refreshing invalidates the previous pair. This actor therefore
/// serializes refreshes per account, always starts from the latest persisted tokens, and keeps a
/// rotated pair in memory if persisting it fails so the session is not lost.
actor OAuthTokenRefresher {
    struct Store: Sendable {
        var load: @Sendable (Int64) async throws -> Account?
        var save: @Sendable (Account) async throws -> Void

        static let database = Store(
            load: { id in
                @Dependency(\.defaultDatabase) var database
                return try await database.read { db in try Account.find(Optional(id)).fetchOne(db) }
            },
            save: { account in
                @Dependency(\.defaultDatabase) var database
                try await database.write { db in
                    // Update instead of upsert: an account deleted during the refresh must stay deleted
                    try Account.update(account).execute(db)
                }
            }
        )
    }

    static let shared = OAuthTokenRefresher(store: .database)

    private static let logger = Logger(subsystem: "com.stefkors.gitlab", category: "GitHubOAuth")

    /// Refresh this long before the access token actually expires.
    private let leeway: TimeInterval
    private let store: Store
    private let transport: OAuthTransport
    private let now: @Sendable () -> Date

    private var inFlight: [Int64: Task<Account, Error>] = [:]
    /// Rotated tokens that could not be persisted yet.
    private var unsaved: [Int64: Account] = [:]

    init(
        store: Store,
        transport: @escaping OAuthTransport = GitHubOAuth.urlSessionTransport,
        leeway: TimeInterval = 5 * 60,
        now: @escaping @Sendable () -> Date = { Date.now }
    ) {
        self.store = store
        self.transport = transport
        self.leeway = leeway
        self.now = now
    }

    /// Returns an account whose access token is safe to use.
    /// - Parameter rejectedToken: pass the token the API just answered 401 for to force a refresh
    ///   (unless another caller already rotated it).
    func validAccount(_ account: Account, rejectedToken: String? = nil) async throws -> Account {
        guard let id = account.id, account.refreshToken != nil else {
            return account
        }

        while true {
            // Join a refresh that is already running instead of consuming the single-use refresh token twice.
            // The in-flight entry is registered before any suspension point, so concurrent callers always see it.
            if let task = inFlight[id] {
                let result = try await task.value
                if let rejectedToken, result.token == rejectedToken { continue }
                return result
            }

            let task = Task { () -> Account in
                do {
                    let result = try await self.resolve(account, id: id, rejectedToken: rejectedToken)
                    self.inFlight[id] = nil
                    return result
                } catch {
                    self.inFlight[id] = nil
                    throw error
                }
            }
            inFlight[id] = task
            return try await task.value
        }
    }

    private func resolve(_ account: Account, id: Int64, rejectedToken: String?) async throws -> Account {
        let latest = await latestAccount(for: id, fallback: account)
        let needsRefresh = rejectedToken.map { $0 == latest.token } ?? isExpiring(latest)
        guard needsRefresh else { return latest }
        return try await refresh(latest)
    }

    private func refreshEndpoint(for account: Account) -> URL {
        switch account.provider {
        case .GitHub: GitHubOAuth.tokenEndpoint
        case .GitLab: GitLabOAuth.tokenEndpoint(for: account.instance)
        }
    }

    private func refreshForm(for account: Account, refreshToken: String) -> [String: String] {
        switch account.provider {
        case .GitHub:
            ["client_id": GitHubOAuth.clientID, "grant_type": "refresh_token", "refresh_token": refreshToken]
        case .GitLab:
            // GitLab requires the redirect_uri of the original authorization request
            ["client_id": GitLabOAuth.clientID, "grant_type": "refresh_token", "refresh_token": refreshToken,
             "redirect_uri": GitLabOAuth.redirectURI]
        }
    }

    private func isExpiring(_ account: Account) -> Bool {
        guard let expiresAt = account.tokenExpiresAt else { return false }
        return expiresAt.timeIntervalSince(now()) <= leeway
    }

    private func latestAccount(for id: Int64, fallback: Account) async -> Account {
        if let pending = unsaved[id] {
            do {
                try await store.save(pending)
                unsaved[id] = nil
            } catch {
                Self.logger.error("Retrying save of rotated OAuth tokens failed: \(error.localizedDescription, privacy: .public)")
            }
            return pending
        }
        return ((try? await store.load(id)) ?? nil) ?? fallback
    }

    private func refresh(_ account: Account) async throws -> Account {
        guard let refreshToken = account.refreshToken else { return account }
        if let expiry = account.refreshTokenExpiresAt, expiry <= now() {
            throw OAuthError.reauthenticationRequired
        }

        // Neither GitHub device-flow tokens nor GitLab PKCE tokens need a client secret to refresh.
        let data = try await GitHubOAuth.postForm(refreshEndpoint(for: account), refreshForm(for: account, refreshToken: refreshToken), transport: transport)

        let response = try JSONDecoder().decode(OAuthTokenResponse.self, from: data)
        guard let token = response.token(now: now()) else {
            switch response.error {
            case "bad_refresh_token", "invalid_grant":
                throw OAuthError.reauthenticationRequired
            default:
                throw OAuthError.server(response.errorDescription ?? response.error ?? "unknown error")
            }
        }

        var updated = account
        updated.token = token.accessToken
        updated.refreshToken = token.refreshToken
        updated.tokenExpiresAt = token.accessTokenExpiresAt
        updated.refreshTokenExpiresAt = token.refreshTokenExpiresAt

        do {
            try await store.save(updated)
        } catch {
            // The old refresh token is already invalid; keep the new pair so the next call can retry saving.
            Self.logger.error("Failed to persist refreshed OAuth tokens: \(error.localizedDescription, privacy: .public)")
            if let id = updated.id { unsaved[id] = updated }
        }
        return updated
    }
}
