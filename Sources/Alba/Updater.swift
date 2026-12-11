import AppKit
import AlbaKit

/// Checks the GitHub releases of Alba and installs a newer one in place.
/// Each release carries Alba.zip (for this updater) and Alba.dmg (for a first install).
/// The repository is public, so no credentials are involved.
@MainActor
@Observable
final class Updater {
    static let shared = Updater()
    static let repository = "Ivanzu37/Alba"
    static let autoCheckKey = "checkForUpdates"

    struct Release: Decodable {
        struct Asset: Decodable {
            let name: String
            let browserDownloadURL: URL

            enum CodingKeys: String, CodingKey {
                case name
                case browserDownloadURL = "browser_download_url"
            }
        }
        let tagName: String
        let body: String?
        let assets: [Asset]

        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name", body, assets
        }

        var version: String { tagName.hasPrefix("v") ? String(tagName.dropFirst()) : tagName }
        var archive: URL? { assets.first { $0.name == "Alba.zip" }?.browserDownloadURL }
    }

    private(set) var available: Release?
    private(set) var busy = false
    @ObservationIgnored private var timer: Timer?

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    /// Checks now and then once a day, quietly: only a newer version gets a word.
    func startAutomaticChecks() {
        timer?.invalidate()
        guard AppSetting.bool(Self.autoCheckKey) else { return }
        Task { await check(userInitiated: false) }
        timer = Timer.scheduledTimer(withTimeInterval: 24 * 60 * 60, repeats: true) { _ in
            Task { @MainActor in await Updater.shared.check(userInitiated: false) }
        }
    }

    func check(userInitiated: Bool) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let release = try await latest()
            guard Version.isNewer(release.version, than: Self.currentVersion) else {
                available = nil
                if userInitiated { inform("Tienes la última versión", "Alba \(Self.currentVersion) está al día.") }
                return
            }
            available = release
            let offeredKey = "offeredVersion"
            if userInitiated || UserDefaults.standard.string(forKey: offeredKey) != release.version {
                UserDefaults.standard.set(release.version, forKey: offeredKey)
                offer(release)
            }
        } catch {
            if userInitiated { inform("No se pudo buscar actualizaciones", error.localizedDescription) }
        }
    }

    private func latest() async throws -> Release {
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/\(Self.repository)/releases/latest")!)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Alba/\(Self.currentVersion)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw UpdateError.noRelease }
        return try JSONDecoder().decode(Release.self, from: data)
    }

    private func offer(_ release: Release) {
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = "Alba \(release.version) está disponible"
        let notes = (release.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        alert.informativeText = "Tienes la \(Self.currentVersion)." + (notes.isEmpty ? "" : "\n\n" + notes)
        alert.addButton(withTitle: "Instalar y reiniciar")
        alert.addButton(withTitle: "Más tarde")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        Task { await install(release) }
    }

    func install(_ release: Release) async {
        guard !busy else { return }
        let target = Bundle.main.bundleURL
        guard !target.path.contains("/AppTranslocation/") else {
            inform("Mueve Alba a Aplicaciones", "Alba se está ejecutando desde la imagen de disco. Arrástrala a Aplicaciones, ábrela desde ahí y vuelve a buscar actualizaciones.")
            return
        }
        guard let archive = release.archive else {
            inform("Esta versión no trae Alba.zip", "Descárgala a mano desde github.com/\(Self.repository)/releases.")
            return
        }
        busy = true
        defer { busy = false }
        do {
            let staging = FileManager.default.temporaryDirectory.appending(path: "alba-\(release.version)-\(UUID().uuidString.prefix(6))")
            try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
            let (download, _) = try await URLSession.shared.download(from: archive)
            let zip = staging.appending(path: "Alba.zip")
            try FileManager.default.moveItem(at: download, to: zip)
            try await run("/usr/bin/ditto", ["-x", "-k", zip.path, staging.path])
            let fresh = staging.appending(path: "Alba.app")
            // Only an app signed with the same certificate replaces this one.
            guard try await requirement(of: fresh) == (try await requirement(of: target)) else { throw UpdateError.foreignSignature }
            relaunch(replacing: target, with: fresh)
        } catch {
            inform("No se pudo instalar Alba \(release.version)", error.localizedDescription)
        }
    }

    /// A shell waits for Alba to quit, swaps the bundle, and opens the new one.
    private func relaunch(replacing target: URL, with fresh: URL) {
        let script = """
        while kill -0 \(ProcessInfo.processInfo.processIdentifier) 2>/dev/null; do sleep 0.2; done
        rm -rf "\(target.path)" && /usr/bin/ditto "\(fresh.path)" "\(target.path)" && /usr/bin/open "\(target.path)"
        """
        let shell = Process()
        shell.executableURL = URL(fileURLWithPath: "/bin/sh")
        shell.arguments = ["-c", script]
        try? shell.run()
        NSApp.terminate(nil)
    }

    /// Verifies the signature, then reads its designated requirement, which names the signing certificate.
    private func requirement(of app: URL) async throws -> String {
        try await run("/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path])
        let details = try await run("/usr/bin/codesign", ["-d", "-r-", app.path])
        guard let line = details.split(separator: "\n").first(where: { $0.hasPrefix("designated => ") }) else {
            throw UpdateError.foreignSignature
        }
        return String(line)
    }

    @discardableResult
    private func run(_ tool: String, _ arguments: [String]) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            let pipe = Pipe()
            process.executableURL = URL(fileURLWithPath: tool)
            process.arguments = arguments
            process.standardOutput = pipe
            process.standardError = pipe
            process.terminationHandler = { finished in
                let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                if finished.terminationStatus == 0 {
                    continuation.resume(returning: output)
                } else {
                    continuation.resume(throwing: UpdateError.tool(tool, output))
                }
            }
            do { try process.run() } catch { continuation.resume(throwing: error) }
        }
    }

    private func inform(_ title: String, _ text: String) {
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.runModal()
    }
}

enum UpdateError: LocalizedError {
    case noRelease, foreignSignature, tool(String, String)

    var errorDescription: String? {
        switch self {
        case .noRelease: "Todavía no hay ninguna versión publicada."
        case .foreignSignature: "La descarga no está firmada como esta copia de Alba."
        case .tool(let tool, let output): "\((tool as NSString).lastPathComponent) falló: \(output.prefix(200))"
        }
    }
}
