import AppKit
import SwiftUI

/// The archive of saved backgrounds and which one each macOS desktop shows.
/// Lives in ~/Library/Application Support/Alba/fondos.json.
@MainActor
@Observable
final class Library {
    static let shared = Library()

    private struct Saved: Codable {
        var wallpapers: [Wallpaper]
        var assignments: [String: UUID]
        var fallback: UUID
    }

    var wallpapers: [Wallpaper] { didSet { scheduleSave() } }
    /// Desktop (Space) id -> background id.
    var assignments: [String: UUID] { didSet { scheduleSave() } }
    /// Shown on desktops with no background of their own.
    var fallback: UUID { didSet { scheduleSave() } }
    /// Display id -> the desktop showing on it now.
    private(set) var activeSpaces: [String: String] = [:]
    private(set) var desktops: [Desktop] = []

    private var saveTask: Task<Void, Never>?

    static var folder: URL {
        let dir = URL.applicationSupportDirectory.appending(path: "Alba", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static var file: URL { folder.appending(path: "fondos.json") }

    private init() {
        if !Snapshot.requested, let data = try? Data(contentsOf: Self.file),
           let saved = try? JSONDecoder().decode(Saved.self, from: data), !saved.wallpapers.isEmpty {
            wallpapers = saved.wallpapers
            assignments = saved.assignments
            fallback = saved.fallback
        } else {
            let first = Wallpaper()
            wallpapers = [first]
            assignments = [:]
            fallback = first.id
        }
        refreshSpaces(sync: false)
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { Library.shared.refreshSpaces() }
        }
    }

    func refreshSpaces(sync: Bool = true) {
        let state = Desktops.read()
        desktops = state.desktops
        withAnimation(.smooth(duration: 0.7)) {
            activeSpaces = state.active
        }
        if sync && !Snapshot.requested { WallpaperSync.apply() }
    }

    /// The desktop showing on the main screen: the one Settings edits.
    var currentDesktop: Desktop? {
        let space = space(onDisplay: Desktops.displayID(CGMainDisplayID()))
        return desktops.first { $0.id == space }
    }

    func wallpaper(forDisplay display: String) -> Wallpaper {
        wallpaper(forSpace: space(onDisplay: display))
    }

    /// With "Displays have separate Spaces" off, Mission Control files every screen under "Main".
    private func space(onDisplay display: String) -> String? {
        activeSpaces[display] ?? activeSpaces["Main"] ?? activeSpaces.values.first
    }

    func wallpaper(forSpace space: String?) -> Wallpaper {
        let id = space.flatMap { assignments[$0] } ?? fallback
        return wallpapers.first { $0.id == id } ?? wallpapers[0]
    }

    /// The background on the current desktop, editable in place.
    var current: Wallpaper {
        get { wallpaper(forSpace: currentDesktop?.id) }
        set {
            guard let index = wallpapers.firstIndex(where: { $0.id == newValue.id }) else { return }
            wallpapers[index] = newValue
        }
    }

    func use(_ wallpaper: Wallpaper, on desktop: Desktop?) {
        if let desktop { assignments[desktop.id] = wallpaper.id } else { fallback = wallpaper.id }
    }

    func desktops(using wallpaper: Wallpaper) -> [Desktop] {
        desktops.filter { (assignments[$0.id] ?? fallback) == wallpaper.id }
    }

    @discardableResult
    func add(_ wallpaper: Wallpaper) -> Wallpaper {
        wallpapers.append(wallpaper)
        return wallpaper
    }

    func remove(_ wallpaper: Wallpaper) {
        guard wallpapers.count > 1 else { return }
        wallpapers.removeAll { $0.id == wallpaper.id }
        if fallback == wallpaper.id { fallback = wallpapers[0].id }
        assignments = assignments.filter { $0.value != wallpaper.id }
        if wallpaper.background == .image, !wallpapers.contains(where: { $0.imagePath == wallpaper.imagePath }) {
            try? FileManager.default.removeItem(atPath: wallpaper.imagePath)
        }
    }

    func nextName(_ base: String) -> String {
        let names = Set(wallpapers.map(\.name))
        guard names.contains(base) else { return base }
        return (2...).lazy.map { "\(base) \($0)" }.first { !names.contains($0) }!
    }

    private func scheduleSave() {
        guard !Snapshot.requested else { return }
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .seconds(0.5))
            guard !Task.isCancelled else { return }
            let saved = Saved(wallpapers: wallpapers, assignments: assignments, fallback: fallback)
            if let data = try? JSONEncoder().encode(saved) { try? data.write(to: Self.file, options: .atomic) }
            WallpaperSync.apply()
        }
    }
}

/// A macOS desktop (Space) as Mission Control numbers it.
struct Desktop: Identifiable, Hashable {
    let id: String
    let number: Int
    var title: String { "Escritorio \(number)" }
}

// SkyLight calls behind Mission Control. Not public API, but stable for years and
// the only way to know which desktop is showing.
@_silgen_name("CGSMainConnectionID") nonisolated private func CGSMainConnectionID() -> Int32
@_silgen_name("CGSCopyManagedDisplaySpaces") nonisolated private func CGSCopyManagedDisplaySpaces(_ connection: Int32) -> CFArray?

nonisolated enum Desktops {
    static func read() -> (desktops: [Desktop], active: [String: String]) {
        guard let displays = CGSCopyManagedDisplaySpaces(CGSMainConnectionID()) as? [[String: Any]] else {
            return ([], [:])
        }
        var desktops: [Desktop] = []
        var active: [String: String] = [:]
        for display in displays {
            let displayID = display["Display Identifier"] as? String ?? "Main"
            for space in display["Spaces"] as? [[String: Any]] ?? [] where space["type"] as? Int == 0 {
                desktops.append(Desktop(id: key(space), number: desktops.count + 1))
            }
            if let current = display["Current Space"] as? [String: Any] {
                active[displayID] = key(current)
            }
        }
        return (desktops, active)
    }

    /// The first desktop often has an empty uuid; its managed id is stable instead.
    private static func key(_ space: [String: Any]) -> String {
        if let uuid = space["uuid"] as? String, !uuid.isEmpty { return uuid }
        return "space-\(space["ManagedSpaceID"] as? Int ?? space["id64"] as? Int ?? 0)"
    }

    /// The identifier Mission Control uses for a display. Plain Core Graphics,
    /// so SwiftUI may ask from any thread.
    static func displayID(_ display: CGDirectDisplayID) -> String {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(display)?.takeRetainedValue() else { return "Main" }
        return CFUUIDCreateString(nil, uuid) as String
    }

    static func displayID(_ screen: NSScreen) -> String {
        let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        return number.map { displayID($0) } ?? "Main"
    }
}
