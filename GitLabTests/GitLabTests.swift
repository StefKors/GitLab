//
//  GitLabTests.swift
//  GitLabTests
//
//  Created by Stef Kors on 13/09/2021.
//

import XCTest
import GRDB
@testable import Merger

class GitLabTests: XCTestCase {

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    private static func calendar(offset: Int) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: offset)!
        return calendar
    }

    func testGitLabDateParsing() throws {

        let input = "2023-10-16T15:03:08+02:00"
        let parsedDate = Date.from(input)
        if let parsedDate {
            let cal = Self.calendar(offset: 7200).dateComponents([.year, .month, .day, .hour, .minute, .timeZone], from: parsedDate)
            XCTAssertEqual(cal.year, 2023)
            XCTAssertEqual(cal.month, 10)
            XCTAssertEqual(cal.day, 16)
            XCTAssertEqual(cal.hour, 15)
            XCTAssertEqual(cal.minute, 3)
            XCTAssertEqual(cal.timeZone?.secondsFromGMT(), 2 * 60 * 60)
        }
        XCTAssertTrue(parsedDate != nil)
        // This is an example of a functional test case.
        // Use XCTAssert and related functions to verify your tests produce the correct results.
    }

    func testGitLabDateParsingBulk() throws {
        let inputs = [
            "2023-10-30T10:40:00+01:00",
            "2023-10-16T15:03:08+02:00",
            "2023-10-10T12:33:24+02:00",
            "2023-08-07T13:02:28+02:00",
            "2023-05-06T17:07:05+02:00",
            "2023-04-26T13:51:54+02:00",
            "2023-10-30T10:40:00+01:00",
            "2023-10-16T15:03:08+02:00",
            "2023-10-10T12:33:24+02:00",
            "2023-08-07T13:02:28+02:00",
            "2023-05-06T17:07:05+02:00",
            "2023-04-26T13:51:54+02:00"
        ]

        for input in inputs {
            let parsedDate = Date.from(input)
            if let parsedDate {
                XCTAssertEqual(Calendar.current.dateComponents([.year], from: parsedDate).year, 2023)
            }
            XCTAssertTrue(parsedDate != nil)
        }
        // This is an example of a functional test case.
        // Use XCTAssert and related functions to verify your tests produce the correct results.
    }

    func testGitLabDateParsingInvalidInput() throws {
        let invalidInputs = [
            "",
            "not-a-date",
            "2023-13-40T99:99:99+99:99"
        ]

        for input in invalidInputs {
            XCTAssertNil(Date.from(input))
        }
    }

    func testGitLabDateParsingFractionalSeconds() throws {
        // GitLab REST API timestamps include fractional seconds, e.g. /v4/events created_at
        let inputs = [
            "2026-08-03T14:22:31.473Z",
            "2026-08-03T14:22:31.000Z"
        ]

        for input in inputs {
            let parsedDate = Date.from(input)
            XCTAssertNotNil(parsedDate, "Failed to parse fractional-seconds timestamp: \(input)")
            if let parsedDate {
                let cal = Self.calendar(offset: 0).dateComponents([.year, .month, .day, .hour, .minute, .second], from: parsedDate)
                XCTAssertEqual(cal.year, 2026)
                XCTAssertEqual(cal.month, 8)
                XCTAssertEqual(cal.day, 3)
                XCTAssertEqual(cal.hour, 14)
                XCTAssertEqual(cal.minute, 22)
                XCTAssertEqual(cal.second, 31)
            }
        }
    }

    func testGitLabDateParsingZuluSuffix() throws {
        // GitHub GraphQL timestamps use a plain Z suffix without fractional seconds
        let input = "2023-07-03T11:47:21Z"
        let parsedDate = Date.from(input)
        XCTAssertNotNil(parsedDate)
        if let parsedDate {
            let cal = Self.calendar(offset: 0).dateComponents([.year, .month, .day, .hour, .minute], from: parsedDate)
            XCTAssertEqual(cal.year, 2023)
            XCTAssertEqual(cal.month, 7)
            XCTAssertEqual(cal.day, 3)
            XCTAssertEqual(cal.hour, 11)
            XCTAssertEqual(cal.minute, 47)
        }
    }

    func testPushEventDecoding() throws {
        // Realistic /v4/events?action=pushed payload
        let json = """
        [
          {
            "id": 122,
            "project_id": 3,
            "action_name": "pushed new",
            "target_id": null,
            "target_iid": null,
            "target_type": null,
            "author_id": 1,
            "target_title": null,
            "created_at": "2026-08-03T14:22:31.473Z",
            "author": {"id": 1, "name": "Stef", "username": "stefkors", "avatar_url": "https://gitlab.com/uploads/avatar.png"},
            "push_data": {"commit_count": 1, "action": "created", "ref_type": "branch", "commit_from": null, "commit_to": "50c09", "ref": "feature-x", "commit_title": "add test"},
            "author_username": "stefkors"
          },
          {
            "id": 121,
            "project_id": 3,
            "action_name": "pushed to",
            "target_id": 44,
            "target_iid": 12,
            "target_type": null,
            "author_id": 1,
            "target_title": null,
            "created_at": "2026-08-03T12:10:05.012Z",
            "author": {"id": 1, "name": "Stef", "username": "stefkors", "avatar_url": null},
            "push_data": {"commit_count": 3, "action": "pushed", "ref_type": "branch", "commit_from": "abc", "commit_to": "def", "ref": "main", "commit_title": "wip"},
            "author_username": "stefkors"
          },
          {
            "id": 120,
            "project_id": 3,
            "action_name": "pushed new",
            "target_id": null,
            "target_iid": null,
            "target_type": null,
            "author_id": 1,
            "target_title": null,
            "created_at": "2026-08-02T09:00:00.000Z",
            "author": {"id": 1, "name": "Stef", "username": "stefkors", "avatar_url": null},
            "push_data": {"commit_count": 1, "action": "created", "ref_type": "tag", "commit_from": null, "commit_to": "aaa", "ref": "v1.2.0", "commit_title": "release"},
            "author_username": "stefkors"
          }
        ]
        """.data(using: .utf8)!

        let events = try JSONDecoder().decode(GitLab.PushEvents.self, from: json)

        XCTAssertEqual(events.count, 3)

        XCTAssertEqual(events[0].actionName, .pushedNew)
        XCTAssertEqual(events[0].projectID, 3)
        XCTAssertNil(events[0].targetID)
        XCTAssertEqual(events[0].pushData?.ref, "feature-x")
        XCTAssertEqual(events[0].pushData?.refType, .branch)
        XCTAssertEqual(events[0].author?.username, "stefkors")

        // target_id / target_iid arrive as integers (or null) in the events API
        XCTAssertEqual(events[1].actionName, .pushedTo)
        XCTAssertEqual(events[1].targetID, 44)
        XCTAssertEqual(events[1].targetIid, 12)
        XCTAssertEqual(events[1].pushData?.action, .pushed)

        XCTAssertEqual(events[2].pushData?.refType, .tag)
        XCTAssertEqual(events[2].pushData?.ref, "v1.2.0")
    }

    func testPerformanceExample() throws {
        XCTAssertTrue(true)
    }

}

final class ReliabilityTests: XCTestCase {
    private func makeDatabase() throws -> DatabaseQueue {
        let db = try DatabaseQueue()
        try db.write { db in
            try db.create(table: "account") { table in
                table.autoIncrementedPrimaryKey("id")
                table.column("token", .text).notNull()
                table.column("instance", .text).notNull()
                table.column("provider", .jsonb).notNull()
                table.column("createdAt", .datetime).notNull()
                table.column("refreshToken", .text)
                table.column("tokenExpiresAt", .datetime)
                table.column("refreshTokenExpiresAt", .datetime)
            }

            try db.create(table: "universalMergeRequest") { table in
                table.column("id", .text).notNull().unique()
                table.column("requestID", .text).notNull()
                table.column("createdAt", .datetime).notNull()
                table.column("provider", .jsonb).notNull()
                table.column("mergeRequest", .jsonb)
                table.column("pullRequest", .jsonb)
                table.column("accountsId", .integer)
                    .references("account", column: "id", onDelete: .cascade)
                    .notNull()
                table.column("type", .jsonb)
            }

            try db.create(table: "launchpadRepo") { table in
                table.column("id", .text).notNull().unique()
                table.column("name", .text).notNull()
                table.column("image", .blob)
                table.column("imageURL", .jsonb)
                table.column("group", .text).notNull()
                table.column("url", .jsonb).notNull()
                table.column("createdAt", .datetime).notNull()
                table.column("updatedAt", .datetime).notNull()
                table.column("provider", .jsonb)
                table.column("hasUpdatedSinceLaunch", .boolean).notNull().defaults(to: false)
            }
        }

        return db
    }

    func testGitHubClientRejectsInvalidInstances() {
        XCTAssertThrowsError(try NetworkManagerGitHub.shared.getClient(instance: ""))
        XCTAssertThrowsError(try NetworkManagerGitHub.shared.getClient(instance: "ftp://github.com"))
    }

    func testGitLabClientRejectsInvalidInstances() {
        XCTAssertThrowsError(try NetworkManagerGitLab.shared.getClient(instance: ""))
        XCTAssertThrowsError(try NetworkManagerGitLab.shared.getClient(instance: "file://local"))
    }

    func testGitHubClientNormalizesDotComInstance() {
        XCTAssertNoThrow(try NetworkManagerGitHub.shared.getClient(instance: "https://github.com"))
        XCTAssertNoThrow(try NetworkManagerGitHub.shared.getClient(instance: "https://api.github.com"))
    }

    func testAccountAndMergeRequestCRUDAndCascadeDelete() throws {
        let db = try makeDatabase()

        var account = Account(token: "token", instance: "https://gitlab.com", provider: .GitLab)
        let request = UniversalMergeRequest(request: .preview, account: account, provider: .GitLab, type: .authoredMergeRequests)

        try db.write { db in
            try account.insert(db)
            var insertedRequest = request
            insertedRequest.accountsId = account.id
            try insertedRequest.insert(db)

            let insertedAccounts = try Account.all().fetchCount(db)
            let insertedRequests = try UniversalMergeRequest.all().fetchCount(db)
            XCTAssertEqual(insertedAccounts, 1)
            XCTAssertEqual(insertedRequests, 1)

            if let accountID = account.id {
                _ = try Account.deleteOne(db, id: accountID)
            }

            let remainingRequests = try UniversalMergeRequest.all().fetchCount(db)
            XCTAssertEqual(remainingRequests, 0)
        }
    }

    func testLaunchpadRepoCRUD() throws {
        let db = try makeDatabase()
        var repo = LaunchpadRepo(
            id: "repo-1",
            name: "GitLab",
            group: "stefkors",
            url: URL(string: "https://gitlab.com/stefkors/gitlab")!,
            provider: .GitLab,
            hasUpdatedSinceLaunch: true
        )

        try db.write { db in
            try repo.insert(db)
            let fetched = try LaunchpadRepo.all().fetchAll(db)
            XCTAssertEqual(fetched.count, 1)
            XCTAssertEqual(fetched.first?.name, "GitLab")
        }
    }

    func testAccountSlotPolicyFreeLimit() {
        let purchasedProductIDs = Set<String>()
        XCTAssertEqual(AccountSlotPolicy.purchasedExtraSlots(for: purchasedProductIDs), 0)
        XCTAssertEqual(AccountSlotPolicy.maxAllowedAccounts(for: purchasedProductIDs), 2)
        XCTAssertTrue(AccountSlotPolicy.canAddAccount(currentCount: 1, purchasedProductIDs: purchasedProductIDs))
        XCTAssertFalse(AccountSlotPolicy.canAddAccount(currentCount: 2, purchasedProductIDs: purchasedProductIDs))
        XCTAssertEqual(
            AccountSlotPolicy.nextRequiredProductID(for: purchasedProductIDs),
            "com.stefkors.gitlab.accountslot.3"
        )
    }

    func testAccountSlotPolicyUsesHighestUnlockedSlot() {
        let purchasedProductIDs = Set([
            "com.stefkors.gitlab.accountslot.3",
            "com.stefkors.gitlab.accountslot.5"
        ])

        XCTAssertEqual(AccountSlotPolicy.purchasedExtraSlots(for: purchasedProductIDs), 3)
        XCTAssertEqual(AccountSlotPolicy.maxAllowedAccounts(for: purchasedProductIDs), 5)
        XCTAssertEqual(
            AccountSlotPolicy.nextRequiredProductID(for: purchasedProductIDs),
            "com.stefkors.gitlab.accountslot.6"
        )
    }

    func testAccountSlotPolicyCapsAtMaximumSupportedAccounts() {
        let purchasedProductIDs = Set(["com.stefkors.gitlab.accountslot.10"])

        XCTAssertEqual(AccountSlotPolicy.maxAllowedAccounts(for: purchasedProductIDs), 10)
        XCTAssertNil(AccountSlotPolicy.nextRequiredProductID(for: purchasedProductIDs))
        XCTAssertFalse(AccountSlotPolicy.canAddAccount(currentCount: 10, purchasedProductIDs: purchasedProductIDs))
    }
}

// MARK: - GitHub OAuth

private final class Mutex<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value
    init(_ value: Value) { self.value = value }
    func withLock<R>(_ body: (inout Value) -> R) -> R {
        lock.lock()
        defer { lock.unlock() }
        return body(&value)
    }
}

private actor CallRecorder {
    private(set) var requests: [URLRequest] = []
    func record(_ request: URLRequest) { requests.append(request) }
}

private func formBody(_ request: URLRequest) -> [String: String] {
    let body = request.httpBody.flatMap { String(data: $0, encoding: .utf8) } ?? ""
    var components = URLComponents()
    components.percentEncodedQuery = body
    return Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
}

final class GitHubOAuthTests: XCTestCase {
    private let referenceDate = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeAccount(
        id: Int64 = 1,
        expiresIn: TimeInterval? = 3600,
        refreshToken: String? = "refresh-1",
        refreshExpiresIn: TimeInterval? = 86_400
    ) -> Account {
        Account(
            id: id,
            token: "access-1",
            instance: "https://github.com",
            provider: .GitHub,
            createdAt: referenceDate,
            refreshToken: refreshToken,
            tokenExpiresAt: expiresIn.map { referenceDate.addingTimeInterval($0) },
            refreshTokenExpiresAt: refreshExpiresIn.map { referenceDate.addingTimeInterval($0) }
        )
    }

    private func makeRefresher(
        persisted: Account?,
        recorder: CallRecorder,
        saved: Mutex<[Account]> = Mutex([]),
        saveFails: Bool = false,
        response: String = #"{"access_token":"access-2","refresh_token":"refresh-2","expires_in":28800,"refresh_token_expires_in":15897600}"#
    ) -> OAuthTokenRefresher {
        let date = referenceDate
        return OAuthTokenRefresher(
            store: .init(
                load: { _ in persisted },
                save: { account in
                    if saveFails { throw NSError(domain: "test", code: 1) }
                    saved.withLock { $0.append(account) }
                }
            ),
            transport: { request in
                await recorder.record(request)
                try await Task.sleep(for: .milliseconds(20))
                return Data(response.utf8)
            },
            now: { date }
        )
    }

    func testDeviceCodeDecoding() throws {
        let json = #"{"device_code":"d","user_code":"WDJB-MJHT","verification_uri":"https://github.com/login/device","expires_in":900,"interval":5}"#
        let code = try JSONDecoder().decode(GitHubDeviceFlow.DeviceCode.self, from: Data(json.utf8))
        XCTAssertEqual(code.userCode, "WDJB-MJHT")
        XCTAssertEqual(code.interval, 5)
    }

    func testPollingHandlesPendingSlowDownAndSuccess() async throws {
        let code = GitHubDeviceFlow.DeviceCode(
            deviceCode: "dev", userCode: "AAAA-BBBB",
            verificationURI: URL(string: "https://github.com/login/device")!, expiresIn: 900, interval: 5
        )
        let responses = Mutex([
            #"{"error":"authorization_pending"}"#,
            #"{"error":"slow_down","interval":10}"#,
            #"{"access_token":"gho_abc","refresh_token":"ghr_abc","expires_in":28800,"refresh_token_expires_in":100}"#
        ])
        let sleeps = Mutex<[Duration]>([])
        let date = referenceDate
        let token = try await GitHubDeviceFlow.pollForToken(
            code,
            transport: { request in
                XCTAssertEqual(formBody(request)["device_code"], "dev")
                return Data(responses.withLock { $0.removeFirst() }.utf8)
            },
            sleep: { duration in sleeps.withLock { $0.append(duration) } },
            now: { date }
        )
        XCTAssertEqual(token.accessToken, "gho_abc")
        XCTAssertEqual(token.refreshToken, "ghr_abc")
        XCTAssertEqual(token.accessTokenExpiresAt, referenceDate.addingTimeInterval(28_800))
        XCTAssertEqual(sleeps.withLock { $0 }, [.seconds(5), .seconds(5), .seconds(10)])
    }

    func testPollingSurvivesTransientOutage() async throws {
        let code = GitHubDeviceFlow.DeviceCode(
            deviceCode: "dev", userCode: "x", verificationURI: URL(string: "https://github.com/login/device")!,
            expiresIn: 900, interval: 1
        )
        let calls = Mutex(0)
        let token = try await GitHubDeviceFlow.pollForToken(
            code,
            transport: { _ in
                switch calls.withLock({ n -> Int in n += 1; return n }) {
                case 1: throw OAuthError.unavailable(statusCode: 503)
                case 2: return Data("no healthy upstream".utf8)
                default: return Data(#"{"access_token":"gho_ok"}"#.utf8)
                }
            },
            sleep: { _ in }
        )
        XCTAssertEqual(token.accessToken, "gho_ok")
    }

    func testRequestCodeReportsOutageReadably() async {
        do {
            _ = try await GitHubDeviceFlow.requestCode(transport: { _ in throw OAuthError.unavailable(statusCode: 503) })
            XCTFail("expected failure")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("temporarily unavailable"))
        }
    }

    func testPollingMapsDeniedAndExpired() async {
        let code = GitHubDeviceFlow.DeviceCode(
            deviceCode: "dev", userCode: "x", verificationURI: URL(string: "https://github.com/login/device")!,
            expiresIn: 900, interval: 1
        )
        for (error, expected) in [("access_denied", OAuthError.denied), ("expired_token", .expired)] {
            do {
                _ = try await GitHubDeviceFlow.pollForToken(
                    code,
                    transport: { _ in Data(#"{"error":"\#(error)"}"#.utf8) },
                    sleep: { _ in }
                )
                XCTFail("expected \(expected)")
            } catch {
                XCTAssertEqual(error as? OAuthError, expected)
            }
        }
    }

    func testNonExpiringAndNonOAuthAccountsAreNeverRefreshed() async throws {
        let recorder = CallRecorder()
        let refresher = makeRefresher(persisted: nil, recorder: recorder)
        var pat = makeAccount(refreshToken: nil)
        pat.tokenExpiresAt = nil
        _ = try await refresher.validAccount(pat)
        let freshOAuth = try await refresher.validAccount(makeAccount(expiresIn: 3600), rejectedToken: nil)
        XCTAssertEqual(freshOAuth.token, "access-1")
        let calls = await recorder.requests.count
        XCTAssertEqual(calls, 0)
    }

    func testExpiringTokenIsRefreshedAndPersisted() async throws {
        let recorder = CallRecorder()
        let saved = Mutex<[Account]>([])
        let account = makeAccount(expiresIn: 60) // inside the 5 minute leeway
        let refresher = makeRefresher(persisted: account, recorder: recorder, saved: saved)

        let result = try await refresher.validAccount(account)

        XCTAssertEqual(result.token, "access-2")
        XCTAssertEqual(result.refreshToken, "refresh-2")
        XCTAssertEqual(result.tokenExpiresAt, referenceDate.addingTimeInterval(28_800))
        XCTAssertEqual(saved.withLock { $0 }.map(\.token), ["access-2"])

        let requests = await recorder.requests
        XCTAssertEqual(requests.count, 1)
        let form = formBody(requests[0])
        XCTAssertEqual(form["grant_type"], "refresh_token")
        XCTAssertEqual(form["refresh_token"], "refresh-1")
        XCTAssertEqual(form["client_id"], GitHubOAuth.clientID)
        XCTAssertNil(form["client_secret"], "device-flow tokens refresh without a client secret")
    }

    func testConcurrentCallersShareOneRefresh() async throws {
        let recorder = CallRecorder()
        let account = makeAccount(expiresIn: 10)
        let refresher = makeRefresher(persisted: account, recorder: recorder)

        let tokens = try await withThrowingTaskGroup(of: String.self) { group in
            for _ in 0..<5 { group.addTask { try await refresher.validAccount(account).token } }
            return try await group.reduce(into: []) { $0.append($1) }
        }

        XCTAssertEqual(Set(tokens), ["access-2"])
        let calls = await recorder.requests.count
        XCTAssertEqual(calls, 1, "refresh tokens are single use, so only one refresh may happen")
    }

    func testRejectedTokenForcesRefreshEvenIfNotExpired() async throws {
        let recorder = CallRecorder()
        let account = makeAccount(expiresIn: 3600)
        let refresher = makeRefresher(persisted: account, recorder: recorder)
        let result = try await refresher.validAccount(account, rejectedToken: "access-1")
        XCTAssertEqual(result.token, "access-2")
    }

    func testRejectedTokenAlreadyRotatedDoesNotRefreshAgain() async throws {
        let recorder = CallRecorder()
        var rotated = makeAccount(expiresIn: 3600)
        rotated.token = "access-2"
        let refresher = makeRefresher(persisted: rotated, recorder: recorder)
        let result = try await refresher.validAccount(makeAccount(), rejectedToken: "access-1")
        XCTAssertEqual(result.token, "access-2")
        let calls = await recorder.requests.count
        XCTAssertEqual(calls, 0)
    }

    func testBadRefreshTokenRequiresReauthentication() async {
        let recorder = CallRecorder()
        let account = makeAccount(expiresIn: 10)
        let refresher = makeRefresher(
            persisted: account, recorder: recorder,
            response: #"{"error":"bad_refresh_token","error_description":"The refresh token passed is incorrect or expired."}"#
        )
        do {
            _ = try await refresher.validAccount(account)
            XCTFail("expected failure")
        } catch {
            XCTAssertEqual(error as? OAuthError, .reauthenticationRequired)
        }
    }

    func testExpiredRefreshTokenSkipsNetwork() async {
        let recorder = CallRecorder()
        let account = makeAccount(expiresIn: -10, refreshExpiresIn: -1)
        let refresher = makeRefresher(persisted: account, recorder: recorder)
        do {
            _ = try await refresher.validAccount(account)
            XCTFail("expected failure")
        } catch {
            XCTAssertEqual(error as? OAuthError, .reauthenticationRequired)
        }
        let calls = await recorder.requests.count
        XCTAssertEqual(calls, 0)
    }

    func testRotatedTokensSurviveFailedPersistence() async throws {
        let recorder = CallRecorder()
        let account = makeAccount(expiresIn: 10)
        let refresher = makeRefresher(persisted: account, recorder: recorder, saveFails: true)

        let first = try await refresher.validAccount(account)
        let second = try await refresher.validAccount(account)

        XCTAssertEqual(first.token, "access-2")
        XCTAssertEqual(second.token, "access-2")
        let calls = await recorder.requests.count
        XCTAssertEqual(calls, 1, "must not reuse the already-consumed refresh token")
    }
}

// MARK: - GitLab OAuth

final class GitLabOAuthTests: XCTestCase {
    func testCodeChallengeMatchesRFC7636Example() {
        let session = GitLabOAuth.Session(state: "s", codeVerifier: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
        XCTAssertEqual(session.codeChallenge, "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    }

    func testAuthorizationURLCarriesPKCEParameters() {
        let session = GitLabOAuth.Session()
        let items = URLComponents(url: session.authorizationURL, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let values = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(values["client_id"], GitLabOAuth.clientID)
        XCTAssertEqual(values["redirect_uri"], "mergerequests://oauth/callback")
        XCTAssertEqual(values["response_type"], "code")
        XCTAssertEqual(values["code_challenge_method"], "S256")
        XCTAssertEqual(values["code_challenge"], session.codeChallenge)
        XCTAssertEqual(values["state"], session.state)
        XCTAssertNil(values["client_secret"])
        XCTAssertGreaterThanOrEqual(session.codeVerifier.count, 43)
    }

    func testCallbackParsing() throws {
        let session = GitLabOAuth.Session(state: "abc", codeVerifier: "v")
        XCTAssertEqual(try session.authorizationCode(from: URL(string: "mergerequests://oauth/callback?code=123&state=abc")!), "123")

        XCTAssertThrowsError(try session.authorizationCode(from: URL(string: "mergerequests://oauth/callback?code=123&state=evil")!))
        XCTAssertThrowsError(try session.authorizationCode(from: URL(string: "mergerequests://oauth/callback?state=abc")!))
        XCTAssertThrowsError(try session.authorizationCode(from: URL(string: "mergerequests://oauth/callback?error=access_denied&state=abc")!)) {
            XCTAssertEqual($0 as? OAuthError, .denied)
        }
    }

    func testTokenExchange() async throws {
        let session = GitLabOAuth.Session(state: "s", codeVerifier: "verifier")
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let token = try await GitLabOAuth.exchange(
            code: "the-code",
            session: session,
            transport: { request in
                XCTAssertEqual(request.url?.absoluteString, "https://gitlab.com/oauth/token")
                let form = formBody(request)
                XCTAssertEqual(form["grant_type"], "authorization_code")
                XCTAssertEqual(form["code"], "the-code")
                XCTAssertEqual(form["code_verifier"], "verifier")
                XCTAssertNil(form["client_secret"])
                return Data(#"{"access_token":"at","refresh_token":"rt","expires_in":7200,"created_at":1}"#.utf8)
            },
            now: { date }
        )
        XCTAssertEqual(token.accessToken, "at")
        XCTAssertEqual(token.refreshToken, "rt")
        XCTAssertEqual(token.accessTokenExpiresAt, date.addingTimeInterval(7200))
    }

    func testOnlyGitLabDotComSupportsOAuth() {
        XCTAssertTrue(GitLabOAuth.supportsOAuth(instance: "https://gitlab.com"))
        XCTAssertTrue(GitLabOAuth.supportsOAuth(instance: "https://www.gitlab.com"))
        XCTAssertFalse(GitLabOAuth.supportsOAuth(instance: "https://gitlab.example.com"))
    }

    func testGitLabRefreshSendsRedirectURIWithoutSecret() async throws {
        let recorder = CallRecorder()
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let account = Account(
            id: 7, token: "old", instance: "https://gitlab.com", provider: .GitLab, createdAt: date,
            refreshToken: "rt-1", tokenExpiresAt: date.addingTimeInterval(30), refreshTokenExpiresAt: nil
        )
        let refresher = OAuthTokenRefresher(
            store: .init(load: { _ in account }, save: { _ in }),
            transport: { request in
                await recorder.record(request)
                return Data(#"{"access_token":"new","refresh_token":"rt-2","expires_in":7200}"#.utf8)
            },
            now: { date }
        )

        let refreshed = try await refresher.validAccount(account)

        XCTAssertEqual(refreshed.token, "new")
        XCTAssertEqual(refreshed.refreshToken, "rt-2")
        let requests = await recorder.requests
        XCTAssertEqual(requests.first?.url?.absoluteString, "https://gitlab.com/oauth/token")
        let form = formBody(requests[0])
        XCTAssertEqual(form["redirect_uri"], GitLabOAuth.redirectURI)
        XCTAssertEqual(form["client_id"], GitLabOAuth.clientID)
        XCTAssertNil(form["client_secret"])
    }

    func testBearerHeaderForAllTokenTypes() {
        XCTAssertEqual(NetworkManagerGitLab.authHeaders(token: "abc"), ["Authorization": "Bearer abc"])
    }
}
