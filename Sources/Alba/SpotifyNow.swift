import AppKit

/// What Spotify is playing. Spotify announces every change with a distributed
/// notification; the details and the cover come from its AppleScript dictionary.
/// Alba never launches Spotify by asking: it only talks to it while it runs.
@MainActor
@Observable
final class SpotifyNow {
    static let shared = SpotifyNow()
    nonisolated static let bundleID = "com.spotify.client"

    private(set) var running = false
    private(set) var playing = false
    private(set) var title: String?
    private(set) var artist: String?
    private(set) var artwork: NSImage?
    private(set) var problem: String?

    @ObservationIgnored private var started = false
    @ObservationIgnored private var artworkURL: String?
    @ObservationIgnored private var timer: Timer?

    func start() {
        guard !started, !Snapshot.requested else { return }
        started = true
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.spotify.client.PlaybackStateChanged"), object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { SpotifyNow.shared.refresh() }
        }
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                guard app?.bundleIdentifier == SpotifyNow.bundleID else { return }
                MainActor.assumeIsolated { SpotifyNow.shared.refresh() }
            }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { _ in
            MainActor.assumeIsolated { SpotifyNow.shared.refresh() }
        }
        refresh()
    }

    /// Sample music for snapshots.
    func showSample() {
        running = true
        playing = true
        title = "Kill Bill"
        artist = "SZA"
    }

    func refresh() {
        running = !NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).isEmpty
        guard running else {
            playing = false
            title = nil
            artist = nil
            artwork = nil
            artworkURL = nil
            return
        }
        do {
            let reply = try run("""
            tell application id "com.spotify.client"
                if player state is stopped then return {"stopped", "", "", ""}
                set t to current track
                return {player state as text, name of t, artist of t, artwork url of t}
            end tell
            """)
            let field = { (index: Int) in reply.atIndex(index)?.stringValue ?? "" }
            playing = field(1) == "playing"
            title = field(2).isEmpty ? nil : field(2)
            artist = field(3).isEmpty ? nil : field(3)
            problem = nil
            loadArtwork(field(4))
        } catch {
            problem = error.localizedDescription
        }
    }

    func playPause() { command("playpause") }
    func next() { command("next track") }
    func previous() { command("previous track") }

    func open() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.bundleID) {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    private func command(_ verb: String) {
        guard running else { return open() }
        _ = try? run("tell application id \"com.spotify.client\" to \(verb)")
        refresh()
    }

    private func loadArtwork(_ link: String) {
        guard link != artworkURL else { return }
        artworkURL = link
        guard let url = URL(string: link), url.scheme == "https" else {
            artwork = nil
            return
        }
        Task {
            guard let (data, _) = try? await URLSession.shared.data(from: url), link == artworkURL else { return }
            artwork = NSImage(data: data)
        }
    }

    private func run(_ source: String) throws -> NSAppleEventDescriptor {
        var error: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
        if let error {
            if error[NSAppleScript.errorNumber] as? Int == -1743 {
                throw FinderDesktop.Failure.script("Alba no tiene permiso para controlar Spotify. Actívalo en Ajustes del Sistema › Privacidad y seguridad › Automatización.")
            }
            throw FinderDesktop.Failure.script(error[NSAppleScript.errorMessage] as? String ?? "Spotify no respondió")
        }
        return result ?? NSAppleEventDescriptor()
    }
}
