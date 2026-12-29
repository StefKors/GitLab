// Captures two windows together, one standing on the other, and nothing else that is on screen.
// The launcher is glass: only the two together show it as it looks in use.
//
// Usage: capture_scene <backdrop window> <front window> <out.png>
// Prints where the front window sits in the picture, in pixels: "x y width height".

import AppKit
import ScreenCaptureKit

@main
struct CaptureScene {
    static func main() async throws {
        let arguments = CommandLine.arguments
        guard arguments.count == 4, let backdropID = UInt32(arguments[1]), let frontID = UInt32(arguments[2]) else {
            fail("Usage: capture_scene <backdrop window> <front window> <out.png>")
        }
        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        guard let backdrop = content.windows.first(where: { $0.windowID == backdropID }),
              let front = content.windows.first(where: { $0.windowID == frontID }),
              let display = content.displays.first(where: { $0.frame.contains(CGPoint(x: backdrop.frame.midX, y: backdrop.frame.midY)) })
        else { fail("The windows are not on screen") }

        // Whatever is off the screen would come out black.
        guard display.frame.contains(backdrop.frame) else { fail("The backdrop doesn't fit on the screen") }

        let filter = SCContentFilter(display: display, including: [backdrop, front])
        let scale = CGFloat(filter.pointPixelScale)
        let configuration = SCStreamConfiguration()
        configuration.sourceRect = backdrop.frame.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
        configuration.width = Int(backdrop.frame.width * scale)
        configuration.height = Int(backdrop.frame.height * scale)
        configuration.showsCursor = false
        configuration.colorSpaceName = CGColorSpace.sRGB
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)

        guard let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { fail("No picture") }
        try png.write(to: URL(filePath: arguments[3]))
        print(Int((front.frame.minX - backdrop.frame.minX) * scale), Int((front.frame.minY - backdrop.frame.minY) * scale),
              Int(front.frame.width * scale), Int(front.frame.height * scale))
    }

    static func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data((message + "\n").utf8))
        exit(1)
    }
}
