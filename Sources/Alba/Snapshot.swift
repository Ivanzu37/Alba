import AppKit
import IOKit.pwr_mgt
import SwiftUI

/// Snapshot mode: APP_SNAPSHOT=/tmp/Alba-shots Alba (tools/snap.sh)
///   wallpaper.png            the wallpaper at 1470x956 pt, clock frozen at Friday 11 December 21:31
///   wallpaper-widgets.png    the same with grey boxes for a typical widget layout
///   wallpaper-long.png       the longest weekday and month, 23:58, with the widget boxes
///   settings-light.png / settings-dark.png   the Settings window
/// Then quits. Never shows the desktop layer and never touches the macOS wallpaper.
enum Snapshot {
    static var requested: Bool { !(ProcessInfo.processInfo.environment["APP_SNAPSHOT"] ?? "").isEmpty }

    /// A typical widget layout on a 13-inch MacBook Air, measured on a 2000x1301 screenshot of a 1470x956 pt screen.
    private static func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> CGRect {
        CGRect(x: x, y: y, width: w, height: h)
    }

    private static let widgets: [CGRect] = [
        box(22, 67, 223, 223),
        box(268, 67, 467, 223),
        box(22, 312, 468, 468),
        box(512, 312, 223, 223),
        box(512, 557, 223, 223),
        box(22, 802, 468, 223),
        box(1461, 661, 468, 468),
        box(75, 1200, 1850, 95),
    ]

    static func run() {
        let dir = ProcessInfo.processInfo.environment["APP_SNAPSHOT"]!
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let friday = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 21, minute: 31))!
        let wednesday = Calendar.current.date(from: DateComponents(year: 2026, month: 9, day: 30, hour: 23, minute: 58))!
        render(WallpaperView(fixedDate: friday), to: "\(dir)/wallpaper.png", guides: false)
        render(WallpaperView(fixedDate: friday), to: "\(dir)/wallpaper-widgets.png", guides: true)
        render(WallpaperView(fixedDate: wednesday), to: "\(dir)/wallpaper-long.png", guides: true)

        Task {
            var awake: IOPMAssertionID = 0
            IOPMAssertionDeclareUserActivity("Snapshots" as CFString, kIOPMUserActiveLocal, &awake)
            try? await Task.sleep(for: .seconds(1.5))
            for mode in ["light", "dark"] {
                NSApp.appearance = NSAppearance(named: mode == "light" ? .aqua : .darkAqua)
                try? await Task.sleep(for: .seconds(0.8))
                capture(to: "\(dir)/settings-\(mode).png")
            }
            print("SNAPSHOT done \(dir)")
            NSApp.terminate(nil)
        }
    }

    private static func render(_ view: WallpaperView, to path: String, guides: Bool) {
        let size = CGSize(width: 1470, height: 956) // grid: ok 13-inch MacBook Air in points
        let factor = size.width / 2000
        let content = view
            .frame(width: size.width, height: size.height)
            .overlay {
                if guides {
                    Canvas { context, _ in
                        for box in widgets {
                            let rect = CGRect(x: box.minX * factor, y: box.minY * factor,
                                              width: box.width * factor, height: box.height * factor)
                            context.fill(Path(roundedRect: rect, cornerRadius: 24 * factor), with: .color(.gray.opacity(0.45)))
                        }
                    }
                }
            }
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            print("SNAPSHOT could not render \(path)")
            return
        }
        try? data.write(to: URL(fileURLWithPath: path))
        print("SNAPSHOT \(path)")
    }

    /// Captures the real Settings window with screencapture (needs Screen
    /// Recording for the app that started this one), or draws the views without it.
    private static func capture(to path: String) {
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }
        guard let window = NSApp.windows.first(where: { $0.isVisible && $0.canBecomeKey }) else {
            print("SNAPSHOT no settings window")
            return
        }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        try? FileManager.default.removeItem(atPath: path)
        for _ in 1...3 {
            let shot = Process()
            shot.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            shot.arguments = ["-x", "-o", "-l", String(window.windowNumber), path]
            try? shot.run()
            shot.waitUntilExit()
            if FileManager.default.fileExists(atPath: path) {
                print("SNAPSHOT \(path)")
                return
            }
            Thread.sleep(forTimeInterval: 0.5)
        }
        guard let view = window.contentView?.superview ?? window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: URL(fileURLWithPath: path))
            print("SNAPSHOT \(path) (fallback drawing)")
        }
    }
}
