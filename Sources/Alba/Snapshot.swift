import AppKit
import IOKit.pwr_mgt
import SwiftUI

/// Snapshot mode: APP_SNAPSHOT=/tmp/Alba-shots Alba (tools/snap.sh)
/// Every image comes from a real window captured with screencapture, because
/// Liquid Glass only renders on screen. Clock frozen at Friday 11 December 21:31.
///   wallpaper-<style>.png       solid, glass, tinted, glassbox, boxes, cards: the default background in each style
///   wallpaper-widgets.png       the default with grey boxes for a typical widget layout
///   wallpaper-long.png          longest weekday and month, 23:58, with the widget boxes
///   settings-<tab>-light.png / -dark.png
/// Then quits. Never shows the desktop layer and never touches the macOS wallpaper.
enum Snapshot {
    static var requested: Bool { !(ProcessInfo.processInfo.environment["APP_SNAPSHOT"] ?? "").isEmpty }

    private static func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> CGRect {
        CGRect(x: x, y: y, width: w, height: h)
    }

    /// A typical widget layout on a 13-inch MacBook Air, measured on a 2000x1301 screenshot of a 1470x956 pt screen.
    private static let widgets: [CGRect] = [
        box(22, 67, 223, 223), box(268, 67, 467, 223), box(22, 312, 468, 468), box(512, 312, 223, 223),
        box(512, 557, 223, 223), box(22, 802, 468, 223), box(1461, 661, 468, 468), box(75, 1200, 1850, 95),
    ]

    private static let screen = CGSize(width: 1470, height: 956) // grid: ok 13-inch MacBook Air in points

    static func run() {
        let dir = ProcessInfo.processInfo.environment["APP_SNAPSHOT"]!
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let friday = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 21, minute: 31))!
        let wednesday = Calendar.current.date(from: DateComponents(year: 2026, month: 9, day: 30, hour: 23, minute: 58))!
        let base = Wallpaper()
        var glass = base
        glass.typeStyle = .glass
        var tinted = base
        tinted.typeStyle = .tinted
        var boxed = base
        boxed.glassBox = true
        var cards = base
        cards.widgets = [DeskWidget(kind: .text), DeskWidget(kind: .spotify), DeskWidget(kind: .calendar), DeskWidget(kind: .weather)]
        WeatherFeed.shared.showSample()
        CalendarFeed.shared.showSample()
        SpotifyNow.shared.showSample()
        var trays = base
        trays.boxes = [DeskBox(title: "Trabajo", x: 0.44, y: 0.52, width: 0.22, height: 0.3, items: []), // grid: ok fractions of the screen
                       DeskBox(title: "Fotos", x: 0.68, y: 0.52, width: 0.12, height: 0.3, items: [])] // grid: ok fractions of the screen

        Task {
            var awake: IOPMAssertionID = 0
            IOPMAssertionDeclareUserActivity("Snapshots" as CFString, kIOPMUserActiveLocal, &awake)
            NSApp.appearance = NSAppearance(named: .aqua)
            for (name, wallpaper) in [("solid", base), ("glass", glass), ("tinted", tinted), ("glassbox", boxed), ("boxes", trays), ("cards", cards)] {
                await capture(WallpaperView(wallpaper: wallpaper, fixedDate: friday), size: screen,
                              to: "\(dir)/wallpaper-\(name).png")
            }
            await capture(guides(WallpaperView(wallpaper: base, fixedDate: friday)), size: screen,
                          to: "\(dir)/wallpaper-widgets.png")
            await capture(guides(WallpaperView(wallpaper: base, fixedDate: wednesday)), size: screen,
                          to: "\(dir)/wallpaper-long.png")

            SettingsWindow.show()
            try? await Task.sleep(for: .seconds(1))
            for mode in ["light", "dark"] {
                NSApp.appearance = NSAppearance(named: mode == "light" ? .aqua : .darkAqua)
                for tab in SettingsTab.allCases {
                    NotificationCenter.default.post(name: .showSettingsTab, object: tab)
                    try? await Task.sleep(for: .seconds(0.8))
                    if let window = NSApp.windows.first(where: { $0.isVisible && $0.canBecomeKey }) {
                        shoot(window, to: "\(dir)/settings-\(tab.rawValue)-\(mode).png")
                    }
                }
            }
            print("SNAPSHOT done \(dir)")
            NSApp.terminate(nil)
        }
    }

    private static func guides(_ view: some View) -> some View {
        let factor = screen.width / 2000
        return view.overlay {
            Canvas { context, _ in
                for box in widgets {
                    let rect = CGRect(x: box.minX * factor, y: box.minY * factor,
                                      width: box.width * factor, height: box.height * factor)
                    context.fill(Path(roundedRect: rect, cornerRadius: 24 * factor), with: .color(.gray.opacity(0.45)))
                }
            }
        }
    }

    /// Opens the view in its own window, waits for glass to settle, captures it, closes it.
    private static func capture(_ view: some View, size: CGSize, to path: String) async {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless,
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        window.center()
        window.orderFrontRegardless()
        try? await Task.sleep(for: .seconds(1.2))
        shoot(window, to: path)
        window.orderOut(nil)
    }

    private static func shoot(_ window: NSWindow, to path: String) {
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
        print("SNAPSHOT failed \(path): Screen Recording permission?")
    }
}
