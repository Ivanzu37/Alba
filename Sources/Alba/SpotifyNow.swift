import AppKit

/// What Spotify is playing. Spotify announces every change with a distributed
/// notification that already carries the song, artist, state and track id, and
/// listening to it needs no permission. The cover comes from Spotify's public
/// oEmbed endpoint. AppleScript (the "control Spotify" permission) is only used
/// for the buttons and to read the song once when Alba starts.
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

    func start() {
        guard !started, !Snapshot.requested else { return }
        started = true
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.spotify.client.PlaybackStateChanged"), object: nil, queue: .main
        ) { note in
            let info = note.userInfo ?? [:]
            MainActor.assumeIsolated { SpotifyNow.shared.apply(info) }
        }
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                guard app?.bundleIdentifier == SpotifyNow.bundleID else { return }
                MainActor.assumeIsolated { SpotifyNow.shared.refresh() }
            }
        }
        refresh()
    }

    /// A PlaybackStateChanged notification: "Player State" is Playing, Paused or Stopped.
    func apply(_ info: [AnyHashable: Any]) {
        running = true
        let state = info["Player State"] as? String
        playing = state == "Playing"
        guard state != "Stopped" else {
            title = nil
            artist = nil
            artwork = nil
            artworkURL = nil
            return
        }
        if let name = info["Name"] as? String, !name.isEmpty { title = name }
        if let by = info["Artist"] as? String { artist = by }
        if let track = info["Track ID"] as? String { loadCover(track: track) }
    }

    /// Sample music for snapshots.
    func showSample() {
        running = true
        playing = true
        title = "Kill Bill"
        artist = "SZA"
    }

    /// Reads the song with AppleScript: at start and after a button. Without the
    /// permission the notifications still keep the card up to date from the next change.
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
                return {player state as text, name of t, artist of t, id of t}
            end tell
            """)
            let field = { (index: Int) in reply.atIndex(index)?.stringValue ?? "" }
            playing = field(1) == "playing"
            title = field(2).isEmpty ? nil : field(2)
            artist = field(3).isEmpty ? nil : field(3)
            problem = nil
            loadCover(track: field(4))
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
        do {
            try run("tell application id \"com.spotify.client\" to \(verb)")
            refresh()
        } catch {
            // Without the "control Spotify" permission, the media keys still reach whatever plays.
            switch verb {
            case "next track": mediaKey(17)
            case "previous track": mediaKey(18)
            default: mediaKey(16)
            }
        }
    }

    /// Presses a media key (NX_KEYTYPE_PLAY 16, NEXT 17, PREVIOUS 18) like the keyboard's.
    private func mediaKey(_ key: Int) {
        for down in [true, false] {
            let state = down ? 0xA : 0xB
            NSEvent.otherEvent(with: .systemDefined, location: .zero,
                               modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)),
                               timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                               data1: (key << 16) | (state << 8), data2: -1)?
                .cgEvent?.post(tap: .cghidEventTap)
        }
    }

    /// "spotify:track:ID" -> the cover image through https://open.spotify.com/oembed.
    private func loadCover(track: String) {
        guard track != artworkURL else { return }
        artworkURL = track
        let parts = track.split(separator: ":")
        guard parts.count == 3, parts[0] == "spotify",
              let page = URL(string: "https://open.spotify.com/\(parts[1])/\(parts[2])"),
              var request = URLComponents(string: "https://open.spotify.com/oembed") else { return }
        request.queryItems = [URLQueryItem(name: "url", value: page.absoluteString)]
        guard let endpoint = request.url else { return }
        Task {
            struct Embed: Decodable { let thumbnail_url: URL }
            guard let (json, _) = try? await URLSession.shared.data(from: endpoint),
                  let embed = try? JSONDecoder().decode(Embed.self, from: json),
                  let (image, _) = try? await URLSession.shared.data(from: embed.thumbnail_url),
                  track == artworkURL else { return }
            artwork = NSImage(data: image)
        }
    }

    @discardableResult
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
