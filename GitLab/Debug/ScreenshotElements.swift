// Draws single parts of the app on a transparent background for Scripts/screenshots/make_elements.sh.
// Every part is the app's own view. Nothing in this file exists in a Release build.

#if DEBUG
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

@MainActor
enum ScreenshotElements {
    static func export(to folder: URL) async {
        do {
            try await ElementExporter.export(statusIcons + parts + rows + tiles, to: folder)
        } catch {
            fatalError("Could not export the elements: \(error)")
        }
    }

    private static let statuses: [(name: String, status: PipelineStatus)] = [
        ("success", .success), ("running", .running), ("failed", .failed), ("warning", .warning), ("manual", .manual), ("pending", .pending),
        ("created", .created), ("scheduled", .scheduled), ("preparing", .preparing), ("waiting", .waitingForResource), ("skipped", .skipped), ("canceled", .canceled)
    ]

    private static var statusIcons: [Element] {
        statuses.map { name, status in
            Element("status-\(name)", pixels: 1200, padding: 8, vector: true) { CIStatusView(status: status) }
        } + [
            Element("status-all", pixels: 2400, padding: 8, vector: true) {
                HStack(spacing: 8) {
                    ForEach(statuses, id: \.name) { CIStatusView(status: $0.status) }
                }
            }
        ]
    }

    private static var parts: [Element] {
        [
            Element("pipeline-running", padding: 8) { PipelineView(pipeline: ScreenshotData.running) },
            Element("pipeline-failed", padding: 8) { PipelineView(pipeline: ScreenshotData.failed) },
            Element("pipeline-manual", padding: 8) { PipelineView(pipeline: ScreenshotData.waiting) },
            Element("pipeline-passed", padding: 8) { PipelineView(pipeline: ScreenshotData.passed, isHoveringRow: true) },
            Element("pipeline-passed-collapsed", pixels: 1200, padding: 8) { PipelineView(pipeline: ScreenshotData.passed) },
            Element("approved", padding: 8) {
                ApprovedReviewIcon(approvedBy: ScreenshotData.authored[2].approvals ?? [], account: nil).screenshotEnvironment()
            },
            Element("merge-train", padding: 8) { MergeTrainIcon() },
            Element("comments", pixels: 1200, padding: 8) { DiscussionCountIcon(count: 12, provider: .GitLab) },
            Element("notification-jobs", pixels: 1800) {
                CIJobsNotificationView(stages: jobs).padding(6).modifier(Card())
            }
        ]
    }

    private static var jobs: [GitLab.FluffyNode?] {
        func stage(_ name: String, _ status: GitLab.StageStatusType, _ jobs: [(String, PipelineStatus)]) -> GitLab.FluffyNode {
            GitLab.FluffyNode(id: name, status: status, name: name, jobs: GitLab.Jobs(edges: jobs.map { job in
                GitLab.JobsEdge(node: GitLab.HeadPipeline(id: job.0, status: job.1, name: job.0))
            }))
        }
        return [
            stage("Build", .success, [("web", .success), ("api", .success)]),
            stage("Test", .failed, [("unit", .success), ("snapshots", .failed), ("end to end", .running)]),
            stage("Deploy", .manual, [("staging", .pending), ("production", .manual)])
        ]
    }

    private static func row(_ request: UniversalMergeRequest) -> some View {
        MergeRequestRowView(rowModel: MergeRequestRowModel(request: request, account: ScreenshotData.accounts.first { $0.id == request.accountsId }))
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .frame(width: 480)
            .modifier(Card())
            .screenshotEnvironment()
    }

    private static var rows: [Element] {
        let names = ["running", "failed", "approved", "github", "merge-train", "manual", "draft"]
        return zip(names, ScreenshotData.authored).map { name, request in
            Element("request-\(name)", pixels: 1800) { row(request) }
        } + [
            Element("requests-stack", pixels: 2000) {
                VStack(spacing: 12) {
                    row(ScreenshotData.authored[2])
                    row(ScreenshotData.authored[0])
                    row(ScreenshotData.authored[1])
                }
            },
            Element("requests-fan", pixels: 2000, padding: 160) {
                ZStack {
                    row(ScreenshotData.authored[1]).rotationEffect(.degrees(-3.5)).offset(y: -76)
                    row(ScreenshotData.authored[0]).rotationEffect(.degrees(-0.5))
                    row(ScreenshotData.authored[2]).rotationEffect(.degrees(3)).offset(y: 76)
                }
            }
        ]
    }

    private static var tiles: [Element] {
        ScreenshotData.repos.map { repo in
            Element("repository-\(repo.name)", pixels: 1200) {
                LaunchpadItem(model: LaunchpadItemModel(repo: repo), activeRepoUrl: .constant(nil))
                    .padding(10)
                    .modifier(Card())
                    .screenshotEnvironment()
            }
        }
    }

    private struct Card: ViewModifier {
        func body(content: Content) -> some View {
            content
                .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.separator) }
                .compositingGroup()
                .shadow(color: .black.opacity(0.22), radius: 14, y: 7)
        }
    }
}

struct Element {
    let name: String
    /// Longest side of the object in pixels. Shadows come on top of that.
    var pixels: CGFloat = 1600
    /// Room for shadows. The script trims what is left over. A tiny object needs a small one, or the
    /// drawing gets too large.
    var padding: CGFloat = 72
    /// Also save a PDF, for shapes that are pure vectors.
    var vector = false
    /// For views with a material, glass or an AppKit control, which only a window can draw. These are at the
    /// scale of the screen, so `pixels` does not apply.
    var inWindow = false
    let view: AnyView

    init(_ name: String, pixels: CGFloat = 1600, padding: CGFloat = 72, vector: Bool = false, inWindow: Bool = false, @ViewBuilder view: () -> some View) {
        self.name = name
        self.pixels = pixels
        self.padding = padding
        self.vector = vector
        self.inWindow = inWindow
        self.view = AnyView(view())
    }
}

@MainActor
enum ElementExporter {
    /// Writes every element in light and dark to `folder`, then a file called `done`.
    static func export(_ elements: [Element], to folder: URL) async throws {
        for scheme in [ColorScheme.light, .dark] {
            let target = folder.appending(path: scheme == .light ? "light" : "dark")
            try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
            for element in elements {
                if element.inWindow {
                    try await show(element, scheme: scheme, target: target.appending(path: "\(element.name).png"))
                    continue
                }
                let view = element.view.fixedSize().padding(element.padding)
                    .environment(\.colorScheme, scheme)
                let renderer = ImageRenderer(content: view)
                renderer.isOpaque = false
                // The first pass runs onAppear, the second one draws the result.
                _ = renderer.cgImage
                try await Task.sleep(for: .milliseconds(50))
                guard let size = renderer.cgImage.map({ CGSize(width: $0.width, height: $0.height) }) else {
                    throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: "\(element.name) drew nothing"])
                }
                renderer.scale = element.pixels / (max(size.width, size.height) - 2 * element.padding)
                guard let image = renderer.cgImage.flatMap(sRGB) else {
                    throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: "\(element.name) drew nothing"])
                }
                try write(image, to: target.appending(path: "\(element.name).png"))
                if element.vector {
                    writePDF(renderer, padding: element.padding, to: target.appending(path: "\(element.name).pdf"))
                }
            }
        }
        try Data().write(to: folder.appending(path: "done"))
    }

    /// Shows a view in a clear window of its own and waits for the script to capture it.
    private static func show(_ element: Element, scheme: ColorScheme, target: URL) async throws {
        let host = NSHostingView(rootView: element.view.fixedSize().padding(element.padding).ignoresSafeArea())
        host.frame.size = host.fittingSize
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: host.fittingSize), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.contentView = host
        // An enlarged view only knows its size once it is on screen.
        window.orderFrontRegardless()
        try await Task.sleep(for: .milliseconds(400))
        await ScreenshotWindow.showOnBackdrop(window)
        window.makeFirstResponder(nil)
        try await Task.sleep(for: .milliseconds(200))
        print("SCREENSHOT_ELEMENT \(window.windowNumber) \(ScreenshotWindow.backdropNumber) \(target.path)")
        fflush(stdout)
        while !FileManager.default.fileExists(atPath: target.path) {
            try await Task.sleep(for: .milliseconds(50))
        }
        window.orderOut(nil)
    }

    /// SwiftUI may draw in another colour space. Every file is plain sRGB, so colours match everywhere.
    private static func sRGB(_ image: CGImage) -> CGImage? {
        guard let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return context.makeImage()
    }

    private static func write(_ image: CGImage, to url: URL) throws {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    }

    private static func writePDF(_ renderer: ImageRenderer<some View>, padding: CGFloat, to url: URL) {
        renderer.render { size, draw in
            // Without most of the padding, which is only there for shadows.
            var box = CGRect(x: 0, y: 0, width: size.width - 2 * padding + 8, height: size.height - 2 * padding + 8)
            guard let context = CGContext(url as CFURL, mediaBox: &box, nil) else { return }
            context.beginPDFPage(nil)
            context.translateBy(x: 4 - padding, y: 4 - padding)
            draw(context)
            context.endPDFPage()
            context.closePDF()
        }
    }
}
#endif
