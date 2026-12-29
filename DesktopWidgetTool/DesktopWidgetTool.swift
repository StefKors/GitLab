//
//  DesktopWidgetTool.swift
//  DesktopWidgetTool
//
//  Created by Stef Kors on 06/03/2024.
//

import AppKit
import ImageIO
import WidgetKit
import SwiftUI
import GRDB
import SQLiteData
import OSLog

// Interactions & open link from widgets https://stackoverflow.com/a/77190038/3199999

/// Shared database accessor for widget extensions
enum WidgetDatabase {
    static let logger = Logger(subsystem: "com.stefkors.gitlab", category: "WidgetDatabase")

    enum WidgetDatabaseError: LocalizedError {
        case missingDatabase

        var errorDescription: String? {
            switch self {
            case .missingDatabase:
                return "Shared widget database was not found in expected locations."
            }
        }
    }

    /// Shared app group identifier used by the main app and widget.
    static let appGroupIdentifiers: [String] = [
        "group.com.stefkors.gitlab"
    ]

    /// Resolve a database file path from the app group first, then legacy documents path.
    static var resolvedDatabasePath: String? {
        let fileManager = FileManager.default

        for groupIdentifier in appGroupIdentifiers {
            if let groupURL = fileManager.containerURL(forSecurityApplicationGroupIdentifier: groupIdentifier) {
                let candidate = groupURL.appending(component: "db.sqlite").path
                if fileManager.fileExists(atPath: candidate) {
                    return candidate
                }
            }
        }

        let documentsCandidate = URL.documentsDirectory.appending(component: "db.sqlite").path
        if fileManager.fileExists(atPath: documentsCandidate) {
            return documentsCandidate
        }

        return nil
    }

    /// Create a read-only database connection for widgets
    static func openDatabase() throws -> DatabaseReader {
        guard let path = resolvedDatabasePath else {
            throw WidgetDatabaseError.missingDatabase
        }

        var configuration = Configuration()
        configuration.readonly = true
        return try DatabasePool(path: path, configuration: configuration)
    }

    // The app writes these tables with SQLiteData, which stores providers, URLs and query types as JSON.
    // Read them with SQLiteData queries too: GRDB's own `fetchAll(db, sql:)` can't decode those columns.

    /// Fetch merge requests of one type, newest first. Reviews that are already approved are left out.
    static func fetchMergeRequests(type: QueryType, database: DatabaseReader) throws -> [UniversalMergeRequest] {
        let requests = try database.read { db in
            try UniversalMergeRequest.order(by: { $0.createdAt.desc() }).fetchAll(db)
        }
        return requests.filter { request in
            request.type == type && !(type == .reviewRequestedMergeRequests && request.isApproved)
        }
    }

    /// Fetch all accounts
    static func fetchAccounts(database: DatabaseReader) throws -> [Account] {
        try database.read { db in
            try Account.order(by: { $0.createdAt.desc() }).fetchAll(db)
        }
    }

    /// Fetch the most recently updated launchpad repos
    static func fetchRepos(limit: Int, database: DatabaseReader) throws -> [LaunchpadRepo] {
        try database.read { db in
            try LaunchpadRepo.order(by: { $0.updatedAt.desc() }).limit(limit).fetchAll(db)
        }
    }
}

/// Loads images while the timeline is built, because widget views can't load them asynchronously.
enum WidgetImageLoader {
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 5
        configuration.timeoutIntervalForResource = 8
        return URLSession(configuration: configuration)
    }()

    static func load(_ urls: Set<URL>) async -> [URL: Data] {
        await withTaskGroup(of: (URL, Data?).self) { group in
            for url in urls {
                group.addTask {
                    let data = try? await session.data(from: url).0
                    return (url, data.flatMap(thumbnail))
                }
            }

            var images: [URL: Data] = [:]
            for await (url, data) in group {
                images[url] = data
            }
            return images
        }
    }

    /// Scales an image down to icon size, widgets have a small memory budget.
    static func thumbnail(_ data: Data) -> Data? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 96
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    }
}

struct SimpleEntry: TimelineEntry {
    let date: Date
    var mergeRequests: [UniversalMergeRequest] = []
    var accounts: [Account] = []
    var repos: [LaunchpadRepo] = []
    var selectedView: QueryType = .authoredMergeRequests
    /// Avatars and repo images, keyed by their URL
    var images: [URL: Data] = [:]
    /// False when the app's database is missing or can't be read
    var isDatabaseAvailable: Bool = true
}

extension SimpleEntry {
    static let preview = sample(for: .authoredMergeRequests)

    /// Sample content for placeholders and the widget gallery
    static func sample(for selectedView: QueryType) -> SimpleEntry {
        let requests: [UniversalMergeRequest] = switch selectedView {
        case .reviewRequestedMergeRequests:
            [.preview2, .previewGitHub, .previewConflicts, .previewManualDeploy]
        default:
            [.preview, .preview2, .preview4, .previewGitHub]
        }

        return SimpleEntry(
            date: .now,
            mergeRequests: requests,
            accounts: [.preview],
            repos: [.preview, .preview2, .preview3],
            selectedView: selectedView
        )
    }
}

struct Provider: TimelineProvider {
    var selectedView: QueryType

    func placeholder(in context: Context) -> SimpleEntry {
        .sample(for: selectedView)
    }

    func getSnapshot(in context: Context, completion: @escaping (SimpleEntry) -> Void) {
        Task {
            let entry = await loadEntry()
            // Show what the widget looks like in the gallery before an account is connected
            completion(context.isPreview && entry.accounts.isEmpty ? .sample(for: selectedView) : entry)
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SimpleEntry>) -> Void) {
        Task {
            let entry = await loadEntry()
            // Refresh every 15 minutes for timely updates, or sooner if no data
            let refreshInterval: TimeInterval = entry.accounts.isEmpty ? 5 * 60 : 15 * 60
            completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(refreshInterval))))
        }
    }

    private func loadEntry() async -> SimpleEntry {
        do {
            let database = try WidgetDatabase.openDatabase()
            let accounts = try WidgetDatabase.fetchAccounts(database: database)
            let mergeRequests = try WidgetDatabase.fetchMergeRequests(type: selectedView, database: database)

            let avatars = mergeRequests.prefix(MergeRequestWidgetList.maxRows).flatMap { request in
                let account = accounts.first { $0.id == request.accountsId }
                return (request.approvals ?? []).compactMap { $0.pictureURL(for: account) }
            }

            return SimpleEntry(
                date: .now,
                mergeRequests: mergeRequests,
                accounts: accounts,
                selectedView: selectedView,
                images: await WidgetImageLoader.load(Set(avatars))
            )
        } catch {
            WidgetDatabase.logger.error("Loading merge requests failed: \(String(describing: error), privacy: .public)")
            return SimpleEntry(date: .now, selectedView: selectedView, isDatabaseAvailable: false)
        }
    }
}

struct AuthoredMergeRequestWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AuthoredMergeRequestWidget", provider: Provider(selectedView: .authoredMergeRequests)) { entry in
            MergeRequestWidgetEntryView(entry: entry)
                .frame(maxHeight: .infinity, alignment: .top)
                .containerBackground(.thickMaterial, for: .widget)
                .isInWidget(true)
                .environment(\.widgetImages, entry.images)
        }
        .configurationDisplayName("Authored Merge Requests")
        .description("All your Authored Merge Requests directly visible.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
    }
}

struct ReviewRequestedMergeRequestWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ReviewRequestedMergeRequestWidget", provider: Provider(selectedView: .reviewRequestedMergeRequests)) { entry in
            MergeRequestWidgetEntryView(entry: entry)
                .frame(maxHeight: .infinity, alignment: .top)
                .containerBackground(.thickMaterial, for: .widget)
                .isInWidget(true)
                .environment(\.widgetImages, entry.images)
        }
        .configurationDisplayName("Review Requested Merge Requests")
        .description("Merge Requests you should review.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
    }
}

struct LaunchPadWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LaunchpadWidget", provider: LaunchPadProvider()) { entry in
            LaunchPadWidgetEntryView(entry: entry)
                .frame(maxHeight: .infinity, alignment: .top)
                .containerBackground(.thickMaterial, for: .widget)
                .isInWidget(true)
                .environment(\.widgetImages, entry.images)
        }
        .configurationDisplayName("Repo Launchpad")
        .description("Quick access to your recently used Repositories")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

/// Specialized provider for LaunchPad widget that only loads repos
struct LaunchPadProvider: TimelineProvider {
    func placeholder(in context: Context) -> SimpleEntry {
        .preview
    }

    func getSnapshot(in context: Context, completion: @escaping (SimpleEntry) -> Void) {
        Task {
            let entry = await loadEntry()
            completion(context.isPreview && entry.repos.isEmpty ? .preview : entry)
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SimpleEntry>) -> Void) {
        Task {
            let entry = await loadEntry()
            // Refresh every 30 minutes for launchpad, or sooner if no repos
            let refreshInterval: TimeInterval = entry.repos.isEmpty ? 10 * 60 : 30 * 60
            completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(refreshInterval))))
        }
    }

    private func loadEntry() async -> SimpleEntry {
        do {
            let database = try WidgetDatabase.openDatabase()
            let accounts = try WidgetDatabase.fetchAccounts(database: database)
            var repos = try WidgetDatabase.fetchRepos(limit: MediumLaunchPadWidgetView.maxItems, database: database)
            for index in repos.indices {
                repos[index].image = repos[index].image.flatMap(WidgetImageLoader.thumbnail)
            }
            let remoteImages = repos.filter { $0.image == nil }.compactMap { URL(string: $0.imageURL) }

            return SimpleEntry(
                date: .now,
                accounts: accounts,
                repos: repos,
                images: await WidgetImageLoader.load(Set(remoteImages))
            )
        } catch {
            WidgetDatabase.logger.error("Loading repos failed: \(String(describing: error), privacy: .public)")
            return SimpleEntry(date: .now, isDatabaseAvailable: false)
        }
    }
}
