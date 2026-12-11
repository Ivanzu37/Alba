import AppKit

/// What plays on the Mac right now, from any player: the Spotify app or web
/// app, Apple Music, YouTube in a browser. Read from macOS's Now Playing
/// (MediaRemote) through tools/adapter: since macOS 15.4 MediaRemote only
/// answers Apple-signed processes, so /usr/bin/perl loads a small dylib that
/// streams one JSON line per change and takes commands on stdin.
@MainActor
@Observable
final class NowPlaying {
    static let shared = NowPlaying()

    private(set) var playing = false
    private(set) var title: String?
    private(set) var artist: String?
    private(set) var artwork: NSImage?
    /// The player, by name ("Spotify", "Música", "Safari").
    private(set) var source: String?
    /// False when the adapter cannot run on this macOS.
    private(set) var available = true

    /// The app that last played something, kept across launches. With nothing
    /// active, a button opens it: a bare "play" would make macOS start Apple Music.
    @ObservationIgnored private var player = UserDefaults.standard.string(forKey: "musicPlayer")
    /// A player is active in Now Playing, so commands reach it.
    @ObservationIgnored private var hasClient = false
    @ObservationIgnored private var process: Process?
    @ObservationIgnored private var input: FileHandle?
    @ObservationIgnored private var buffer = Data()
    @ObservationIgnored private var started = false
    @ObservationIgnored private var failures = 0

    func start() {
        guard !started, !Snapshot.requested else { return }
        started = true
        launch()
    }

    /// Sample music for snapshots.
    func showSample() {
        playing = true
        title = "Kill Bill"
        artist = "SZA"
        source = "Spotify"
    }

    func playPause() { send("toggle") }
    func next() { send("next") }
    func previous() { send("previous") }

    private func send(_ command: String) {
        guard hasClient else { return openPlayer() }
        input?.write(Data((command + "\n").utf8))
    }

    /// Opens the last player, or Spotify when nothing has played yet.
    func openPlayer() {
        for id in [player, "com.spotify.client"].compactMap({ $0 }) {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
                NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
                return
            }
        }
    }

    private func launch() {
        guard let script = Bundle.main.url(forResource: "nowplaying", withExtension: "pl"),
              let library = Bundle.main.url(forResource: "libAlbaNowPlaying", withExtension: "dylib") else {
            available = false
            return
        }
        let child = Process()
        let output = Pipe()
        let commands = Pipe()
        child.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        child.arguments = [script.path, library.path]
        child.standardOutput = output
        child.standardInput = commands
        child.standardError = FileHandle.nullDevice
        output.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            Task { @MainActor in NowPlaying.shared.receive(data) }
        }
        child.terminationHandler = { _ in
            Task { @MainActor in NowPlaying.shared.relaunchLater() }
        }
        do {
            try child.run()
            process = child
            input = commands.fileHandleForWriting
        } catch {
            available = false
        }
    }

    /// The adapter should live as long as Alba; if it dies, try again a few times.
    private func relaunchLater() {
        process = nil
        input = nil
        failures += 1
        guard failures <= 5 else {
            available = false
            return
        }
        Task {
            try? await Task.sleep(for: .seconds(Double(failures) * 2))
            launch()
        }
    }

    private func receive(_ data: Data) {
        buffer.append(data)
        while let newline = buffer.firstIndex(of: UInt8(ascii: "\n")) {
            let line = buffer[buffer.startIndex..<newline]
            buffer.removeSubrange(buffer.startIndex...newline)
            guard let event = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { continue }
            apply(event)
        }
    }

    private func apply(_ event: [String: Any]) {
        if event["error"] != nil {
            available = false
            return
        }
        failures = 0
        available = true
        playing = event["playing"] as? Bool ?? false
        title = event["title"] as? String
        artist = event["artist"] as? String
        // The player's own app when it is one (a Dock web app), else its parent (a browser tab).
        let candidates = [event["bundleID"], event["parentBundleID"]].compactMap { $0 as? String }
        hasClient = !candidates.isEmpty
        if let app = candidates.first(where: { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil }) {
            player = app
            UserDefaults.standard.set(app, forKey: "musicPlayer")
        }
        source = player.flatMap(Self.name(of:))
        // Artwork only comes when it changes: absent means unchanged, "" means none.
        if let encoded = event["artwork"] as? String {
            artwork = Data(base64Encoded: encoded).flatMap(NSImage.init(data:))
        }
    }

    private static func name(of bundleID: String) -> String? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }
}
