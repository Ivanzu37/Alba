import AppKit
import SwiftUI

/// One borderless window per screen at desktop level: above the macOS
/// wallpaper, below desktop icons and widgets. Clicks pass through to the desktop.
@MainActor
final class DesktopLayer {
    static let shared = DesktopLayer()

    private var windows: [NSWindow] = []
    private var screens: [String] = []

    private init() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { DesktopLayer.shared.screensChanged() }
        }
    }

    private static var currentScreens: [String] {
        NSScreen.screens.map { Desktops.displayID($0) + NSStringFromRect($0.frame) }
    }

    /// macOS also posts this when the Dock changes, for instance when the iPhone's
    /// Handoff icon comes and goes. Rebuilding the windows then makes the wallpaper
    /// zoom in and out, so only a real change of screens rebuilds them.
    private func screensChanged() {
        guard Self.currentScreens != screens else { return }
        refresh()
        Droplet.shared.refresh()
        WidgetPanels.shared.refresh()
    }

    var isVisible: Bool {
        get { AppSetting.bool(AppSetting.layerVisible) }
        set {
            UserDefaults.standard.set(newValue, forKey: AppSetting.layerVisible)
            refresh()
        }
    }

    func refresh() {
        screens = Self.currentScreens
        windows.forEach { $0.orderOut(nil) }
        windows = []
        guard isVisible else { return }
        for screen in NSScreen.screens {
            let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)))
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            window.ignoresMouseEvents = true
            window.hasShadow = false
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: DesktopWallpaper(display: Desktops.displayID(screen)))
            window.setFrame(screen.frame, display: false)
            window.orderFront(nil)
            windows.append(window)
        }
    }

    /// The desktop-level window on a screen, for snapshots.
    var windowNumbers: [Int] { windows.map(\.windowNumber) }
}

/// Puts the backdrop (without the clock) on the real macOS wallpaper too, so
/// the lock screen, Mission Control, and the widget tint match the layer.
/// The wallpaper that was there first is kept and comes back when this is turned off.
@MainActor
enum WallpaperSync {
    private static let originalKey = "originalWallpaper"

    private static var pending: Task<Void, Never>?

    /// Sets the macOS wallpaper of the desktop showing on each screen.
    /// macOS keeps one wallpaper per desktop, so this runs again after every desktop change.
    /// Calls close together collapse into one: macOS applies wallpapers asynchronously,
    /// and an on-off toggle in quick succession otherwise lets the older change win.
    static func apply() {
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            perform()
        }
    }

    private static func perform() {
        guard AppSetting.bool(AppSetting.syncWallpaper) else { return restore() }
        let defaults = UserDefaults.standard
        if defaults.string(forKey: originalKey) == nil, let screen = NSScreen.main,
           let current = NSWorkspace.shared.desktopImageURL(for: screen), !current.path.contains("/Alba/") {
            defaults.set(current.path, forKey: originalKey)
        }
        for screen in NSScreen.screens {
            let wallpaper = Library.shared.wallpaper(forDisplay: Desktops.displayID(screen))
            guard let url = file(for: wallpaper, on: screen),
                  NSWorkspace.shared.desktopImageURL(for: screen) != url else { continue }
            try? NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: [:])
        }
        removeUnused()
    }

    private static func restore() {
        guard let path = UserDefaults.standard.string(forKey: originalKey) else { return }
        for screen in NSScreen.screens {
            try? NSWorkspace.shared.setDesktopImageURL(URL(fileURLWithPath: path), for: screen, options: [:])
        }
        UserDefaults.standard.removeObject(forKey: originalKey)
    }

    /// One PNG per look and screen size. The name carries the look, so macOS,
    /// which caches wallpapers by file name, never shows a stale one.
    private static func name(for wallpaper: Wallpaper, size: CGSize) -> String {
        let key = [wallpaper.stripeLight, wallpaper.stripeDark, String(wallpaper.stripeWidth),
                   "\(Int(size.width))x\(Int(size.height))"].joined(separator: "-")
        return "fondo-" + key.replacingOccurrences(of: "#", with: "").replacingOccurrences(of: ".", with: "_") + ".png"
    }

    private static func file(for wallpaper: Wallpaper, on screen: NSScreen) -> URL? {
        if wallpaper.background == .image {
            return wallpaper.imagePath.isEmpty ? nil : URL(fileURLWithPath: wallpaper.imagePath)
        }
        let url = Library.folder.appending(path: name(for: wallpaper, size: screen.frame.size))
        if FileManager.default.fileExists(atPath: url.path) { return url }
        let renderer = ImageRenderer(content: Backdrop(wallpaper: wallpaper)
            .frame(width: screen.frame.width, height: screen.frame.height))
        renderer.scale = screen.backingScaleFactor
        guard let image = renderer.cgImage,
              let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]),
              (try? data.write(to: url)) != nil else { return nil }
        return url
    }

    /// Other desktops still point at their files, so only looks no longer in the archive go.
    private static func removeUnused() {
        let keep = Set(NSScreen.screens.flatMap { screen in
            Library.shared.wallpapers.map { name(for: $0, size: screen.frame.size) }
        })
        let files = (try? FileManager.default.contentsOfDirectory(atPath: Library.folder.path)) ?? []
        for file in files where file.hasPrefix("fondo-") && !keep.contains(file) {
            try? FileManager.default.removeItem(at: Library.folder.appending(path: file))
        }
    }
}
