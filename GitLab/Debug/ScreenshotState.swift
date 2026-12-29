// Seeds a named state for Scripts/screenshots/make_screenshots.sh. Nothing in this file exists in a
// Release build, and nothing changes in a Debug build unless MERGER_SCREENSHOT_STATE is set.

#if DEBUG
import AppKit
import SQLiteData
import SwiftUI

enum ScreenshotState: String, CaseIterable {
    case list
    case reviews
    case repository
    case accounts
    case settings
    case empty

    static let isActive = !(ProcessInfo.processInfo.environment["MERGER_SCREENSHOT_STATE"] ?? "").isEmpty

    static let current: ScreenshotState? = {
        guard isActive, let name = ProcessInfo.processInfo.environment["MERGER_SCREENSHOT_STATE"] else { return nil }
        guard let state = ScreenshotState(rawValue: name) else {
            fatalError("Unknown MERGER_SCREENSHOT_STATE '\(name)'")
        }
        return state
    }()

    /// Fills the in-memory database. The empty state has accounts and nothing to do.
    func seed(_ database: any DatabaseWriter) {
        do {
            try insert(into: database)
        } catch {
            fatalError("Could not fill the database: \(error)")
        }
    }

    private func insert(into database: any DatabaseWriter) throws {
        try database.write { db in
            for account in ScreenshotData.accounts {
                try Account.upsert(Account.Draft(account)).execute(db)
            }
            guard self != .empty else { return }
            for request in ScreenshotData.authored + ScreenshotData.reviews {
                try UniversalMergeRequest.upsert(UniversalMergeRequest.Draft(request)).execute(db)
            }
            for repo in ScreenshotData.repos {
                try LaunchpadRepo.upsert(LaunchpadRepo.Draft(repo)).execute(db)
            }
        }
    }

    /// Shows the window for the script, or draws the single elements instead when it asked for those.
    @MainActor func present() {
        NSApplication.shared.setActivationPolicy(.accessory)
        ScreenshotWindow.setAppearance()
        Task {
            if let folder = ProcessInfo.processInfo.environment["MERGER_ELEMENTS"] {
                await ScreenshotElements.export(to: URL(filePath: folder))
                return
            }
            await ScreenshotWindow.present(window())
        }
    }

    @MainActor private func window() -> NSWindow {
        switch self {
        case .list: menuBarWindow(UserInterface(), height: 556)
        case .reviews: menuBarWindow(UserInterface(selectedView: .reviewRequestedMergeRequests), height: 420)
        case .repository: menuBarWindow(UserInterface(activeRepoUrl: ScreenshotData.repos[0].url), height: 420)
        case .empty: menuBarWindow(UserInterface(), height: 234)
        case .accounts: settingsWindow(.account, height: 366)
        case .settings: settingsWindow(.general, height: 480)
        }
    }

    /// The window under the menu bar item. macOS only opens the real one on a click in the menu bar.
    @MainActor private func menuBarWindow(_ view: UserInterface, height: CGFloat) -> NSWindow {
        let content = view
            .frame(width: 600, height: height)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.separator, lineWidth: 0.5) }
            .screenshotEnvironment()
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 600, height: height), styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = NSHostingView(rootView: content)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.isReleasedWhenClosed = false
        return window
    }

    @MainActor private func settingsWindow(_ tab: SettingsView.Tabs, height: CGFloat) -> NSWindow {
        let size = CGSize(width: 640, height: height)
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        let host = NSHostingView(
            rootView: SettingsView(selectedTab: tab)
                .frame(width: size.width, height: size.height)
                .background(.thinMaterial)
                .ignoresSafeArea()
                .screenshotEnvironment()
        )
        // The title bar lies over the view, so it must not make the window taller.
        host.sizingOptions = []
        host.safeAreaRegions = []
        host.frame = CGRect(origin: .zero, size: size)
        let container = NSView(frame: host.frame)
        container.addSubview(host)
        window.contentView = container
        window.setFrame(CGRect(origin: .zero, size: size), display: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isOpaque = false
        window.backgroundColor = .clear
        window.isReleasedWhenClosed = false
        return window
    }
}

/// Everything the views need, without the network, and holding every animation still.
private struct ScreenshotEnvironment: ViewModifier {
    @StateObject private var settingsState = SettingsState()
    @StateObject private var noticeState = NoticeState()
    @StateObject private var networkState = NetworkState()
    @StateObject private var accountSlotStore = AccountSlotStore.preview

    func body(content: Content) -> some View {
        content
            .environmentObject(noticeState)
            .environmentObject(networkState)
            .environmentObject(settingsState)
            .environmentObject(accountSlotStore)
            .environment(\.isPreview, true)
            .transaction { $0.animation = nil }
    }
}

extension View {
    func screenshotEnvironment() -> some View {
        modifier(ScreenshotEnvironment())
    }
}
#endif
