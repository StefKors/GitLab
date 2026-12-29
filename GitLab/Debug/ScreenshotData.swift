// Invented merge requests, people and repositories for the screenshots. Nothing in this file exists in a
// Release build.

#if DEBUG
import Foundation

enum ScreenshotData {
    static let accounts = [
        Account(id: 1, token: "none", instance: "https://gitlab.com", provider: .GitLab, createdAt: .now.addingTimeInterval(-86_400 * 92), refreshToken: "none"),
        Account(id: 2, token: "none", instance: "https://api.github.com", provider: .GitHub, createdAt: .now.addingTimeInterval(-86_400 * 93), refreshToken: "none")
    ]

    static let repos = [
        LaunchpadRepo(id: "web", name: "web", group: "orchard-lane", url: url("web"), provider: .GitLab, hasUpdatedSinceLaunch: true, updatedAt: .now),
        LaunchpadRepo(id: "ios", name: "ios", group: "orchard-lane", url: url("ios"), provider: .GitLab, hasUpdatedSinceLaunch: true, updatedAt: .now.addingTimeInterval(-60)),
        LaunchpadRepo(id: "api", name: "api", group: "orchard-lane", url: url("api"), provider: .GitLab, hasUpdatedSinceLaunch: true, updatedAt: .now.addingTimeInterval(-120)),
        LaunchpadRepo(id: "kit", name: "design-kit", group: "orchard-lane", url: URL(string: "https://github.com/orchard-lane/design-kit")!, provider: .GitHub, hasUpdatedSinceLaunch: true, updatedAt: .now.addingTimeInterval(-180))
    ]

    static let running = pipeline(.running, [("Build", .success), ("Test", .running), ("Deploy", .created)])
    static let failed = pipeline(.failed, [("Build", .success), ("Test", .failed), ("Deploy", .skipped)])
    static let passed = pipeline(.success, [("Build", .success), ("Test", .success), ("Deploy", .success)])
    static let waiting = pipeline(.running, [("Build", .success), ("Test", .success), ("Deploy", .manual)])
    static let queued = pipeline(.pending, [("Build", .pending), ("Test", .created), ("Deploy", .created)])

    static let authored: [UniversalMergeRequest] = [
        gitLab(482, "Show delivery times in the basket", "web", running, comments: 4),
        gitLab(219, "Fix the crash when a photo has no location", "ios", failed, comments: 2),
        gitLab(1034, "Make search faster with a smaller index", "api", passed, approvedBy: ["Mira", "Jonas"], comments: 7),
        gitHub(77, "Round the corners of every card", passed: false, comments: 3),
        gitLab(479, "Add Dutch and German translations", "web", train, comments: 0),
        gitLab(1029, "Release 3.2", "api", waiting, approvedBy: ["Priya"], comments: 0),
        gitLab(221, "Draft: Move all settings to one page", "ios", queued, comments: 0),
        gitHub(81, "Draw the icons on a 24 point grid", passed: true, approvedBy: ["Tomas"], comments: 5)
    ]

    static let reviews: [UniversalMergeRequest] = [
        gitLab(485, "Remember the last used address", "web", passed, .reviewRequestedMergeRequests, comments: 2),
        gitLab(1037, "Retry a payment when the bank is slow", "api", running, .reviewRequestedMergeRequests, comments: 6),
        gitHub(84, "Add a high contrast theme", passed: true, .reviewRequestedMergeRequests, comments: 3),
        gitLab(224, "Load photos before they scroll into view", "ios", failed, .reviewRequestedMergeRequests, approvedBy: ["Jonas"], comments: 9)
    ]

    private static var train: GitLab.HeadPipeline {
        var train = passed
        train.mergeRequestEventType = .mergeTrain
        return train
    }

    private static func url(_ project: String) -> URL { URL(string: "https://gitlab.com/orchard-lane/\(project)")! }

    /// Newer requests come first in the app, so the order of the lists above is the order on screen.
    private static func date(_ position: Int) -> String {
        Date.now.addingTimeInterval(-3600 * Double(position)).formatted(.iso8601)
    }

    private static var position = 0

    private static func pipeline(_ status: PipelineStatus, _ stages: [(name: String, status: GitLab.StageStatusType)]) -> GitLab.HeadPipeline {
        GitLab.HeadPipeline(
            id: "pipeline-\(status.rawValue)", active: status == .running, status: status,
            stages: GitLab.Stages(edges: stages.map { stage in
                GitLab.StagesEdge(node: GitLab.FluffyNode(id: stage.name, status: stage.status, name: stage.name, jobs: nil))
            }),
            name: nil, detailedStatus: nil, mergeRequestEventType: nil
        )
    }

    private static func gitLab(
        _ number: Int, _ title: String, _ project: String, _ pipeline: GitLab.HeadPipeline, _ type: QueryType = .authoredMergeRequests,
        approvedBy names: [String] = [], comments: Int
    ) -> UniversalMergeRequest {
        position += 1
        let request = GitLab.MergeRequest(
            id: "gid://gitlab/MergeRequest/\(number)", title: title, createdAt: date(position), updatedAt: date(position),
            state: .opened, draft: title.hasPrefix("Draft"), webUrl: url(project), mergeStatusEnum: .canBeMerged,
            approvedBy: GitLab.ApprovedMergeRequests(edges: names.map {
                GitLab.ApprovedMergeRequestsEdge(node: GitLab.Author(id: $0, name: $0, username: $0.lowercased(), avatarUrl: nil))
            }),
            userDiscussionsCount: comments, userNotesCount: comments, headPipeline: pipeline, reference: "\(number)",
            targetProject: GitLab.TargetProject(
                id: project, name: project, path: project, webURL: url(project), avatarUrl: nil, namespace: nil, repository: nil,
                group: GitLab.Group(id: "orchard-lane", name: "orchard-lane", fullName: "orchard-lane", fullPath: "orchard-lane", webURL: nil),
                fetchedAvatarData: nil
            )
        )
        return UniversalMergeRequest(request: request, account: accounts[0], provider: .GitLab, type: type)
    }

    private static func gitHub(
        _ number: Int, _ title: String, passed: Bool, _ type: QueryType = .authoredMergeRequests, approvedBy names: [String] = [], comments: Int
    ) -> UniversalMergeRequest {
        position += 1
        func check(_ name: String, _ done: Bool) -> GitHub.ContextsNode {
            GitHub.ContextsNode(
                id: name, name: name, status: done ? .completed : .inProgress, conclusion: done ? .success : nil, detailsURL: nil, title: nil, url: nil,
                checkSuite: GitHub.CheckSuite(workflowRun: GitHub.WorkflowRun(workflow: GitHub.Workflow(id: name, name: name)))
            )
        }
        let request = GitHub.PullRequestsNode(
            id: "PR_\(number)", title: title, url: "https://github.com/orchard-lane/design-kit/pull/\(number)", state: .open, isDraft: false,
            createdAt: date(position), updatedAt: date(position), headRefName: "change-\(number)", baseRefName: "main",
            reviewDecision: names.isEmpty ? .reviewRequired : .approved, labels: nil, isInMergeQueue: false, locked: false, mergeStateStatus: .clean,
            number: number, permalink: nil, totalCommentsCount: comments,
            repository: GitHub.Repository(
                name: "design-kit", id: "kit", isLocked: false, isArchived: false, url: "https://github.com/orchard-lane/design-kit",
                owner: GitHub.Owner(id: "orchard-lane", login: "orchard-lane", avatarUrl: nil)
            ),
            reviews: GitHub.Reviews(nodes: names.map { GitHub.ReviewsNode(id: $0, state: .approved, author: GitHub.Author(avatarURL: nil, login: $0)) }),
            statusCheckRollup: GitHub.StatusCheckRollup(state: passed ? .success : .pending, contexts: GitHub.Contexts(nodes: [check("Lint", true), check("Snapshots", passed)]))
        )
        return UniversalMergeRequest(request: request, account: accounts[1], provider: .GitHub, type: type)
    }
}
#endif
