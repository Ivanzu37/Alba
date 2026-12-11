import AppKit
import SwiftUI

/// One borderless window per screen at desktop level: above the macOS
/// wallpaper, below desktop icons and widgets. Clicks pass through to the desktop.
@MainActor
final class DesktopLayer {
    static let shared = DesktopLayer()

    private var windows: [NSWindow] = []

    private init() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { DesktopLayer.shared.refresh() }
        }
    }

    var isVisible: Bool {
        get { UserDefaults.standard.object(forKey: Look.Key.layerVisible) as? Bool ?? Look.layerVisible }
        set {
            UserDefaults.standard.set(newValue, forKey: Look.Key.layerVisible)
            refresh()
        }
    }

    func refresh() {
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
            window.contentView = NSHostingView(rootView: WallpaperView())
            window.setFrame(screen.frame, display: false)
            window.orderFront(nil)
            windows.append(window)
        }
    }
}

/// Puts the backdrop (without the clock) on the real macOS wallpaper too, so
/// the lock screen, Mission Control, and the widget tint match the layer.
/// The wallpaper that was there first is kept and comes back when this is turned off.
@MainActor
enum WallpaperSync {
    private static let originalKey = "originalWallpaper"

    private static var folder: URL {
        let dir = URL.applicationSupportDirectory.appending(path: "Alba", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func apply() {
        let defaults = UserDefaults.standard
        let enabled = defaults.object(forKey: Look.Key.syncWallpaper) as? Bool ?? Look.syncWallpaper
        guard enabled else { return restore() }
        if defaults.string(forKey: originalKey) == nil, let screen = NSScreen.main,
           let current = NSWorkspace.shared.desktopImageURL(for: screen) {
            defaults.set(current.path, forKey: originalKey)
        }
        guard let url = renderBackdrop() else { return }
        for screen in NSScreen.screens {
            try? NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: [:])
        }
    }

    private static func restore() {
        guard let path = UserDefaults.standard.string(forKey: originalKey) else { return }
        let url = URL(fileURLWithPath: path)
        for screen in NSScreen.screens {
            try? NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: [:])
        }
        UserDefaults.standard.removeObject(forKey: originalKey)
    }

    /// macOS caches wallpapers by file name, so every render gets a new name
    /// and the old ones are removed.
    private static func renderBackdrop() -> URL? {
        guard let screen = NSScreen.main else { return nil }
        let renderer = ImageRenderer(content: Backdrop().frame(width: screen.frame.width, height: screen.frame.height))
        renderer.scale = screen.backingScaleFactor
        guard let image = renderer.cgImage else { return nil }
        let rep = NSBitmapImageRep(cgImage: image)
        guard let data = rep.representation(using: .png, properties: [:]) else { return nil }
        let old = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        let url = folder.appending(path: "fondo-\(Int(Date.now.timeIntervalSince1970)).png")
        do { try data.write(to: url) } catch { return nil }
        for file in old where file.lastPathComponent.hasPrefix("fondo-") && file != url {
            try? FileManager.default.removeItem(at: file)
        }
        return url
    }
}
