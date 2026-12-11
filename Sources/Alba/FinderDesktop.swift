import AppKit
import AlbaKit

/// Talks to Finder about the desktop: which items are on it, whether Finder
/// arranges them by itself, and moving them into boxes. macOS asks once for
/// permission to control Finder.
@MainActor
enum FinderDesktop {
    enum Failure: LocalizedError {
        case script(String)
        var errorDescription: String? {
            switch self {
            case .script(let message): message
            }
        }
    }

    /// With "Show items on desktop" off, macOS hides the icons and, when the
    /// desktop is revealed, lines them up in its own column: boxes cannot hold them.
    static var iconsHidden: Bool {
        UserDefaults(suiteName: "com.apple.WindowManager")?.bool(forKey: "StandardHideDesktopIcons") == true
    }

    static func openDesktopSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Desktop-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    static func items() throws -> [String] {
        let list = try run("""
        tell application "Finder"
            set names to {}
            repeat with k from 1 to (count of items of desktop)
                try
                    set candidate to item k of desktop
                    if class of candidate is not disk then set end of names to name of candidate
                end try
            end repeat
            return names
        end tell
        """)
        return (0..<list.numberOfItems).compactMap { list.atIndex($0 + 1)?.stringValue }
    }

    /// Finder only keeps icons where they are put when "Sort By" is None.
    static func placesFreely() throws -> Bool {
        let arrangement = try run("""
        tell application "Finder" to return (arrangement of icon view options of window of desktop) as text
        """)
        return arrangement.stringValue == "not arranged"
    }

    /// Switches the desktop to "Sort By: None". The desktop on screen only takes
    /// the change after Finder restarts, so it restarts Finder (it reopens its windows).
    static func allowFreePlacement() async throws {
        try run("""
        tell application "Finder" to set arrangement of icon view options of window of desktop to not arranged
        """)
        let restart = Process()
        restart.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        restart.arguments = ["Finder"]
        try restart.run()
        restart.waitUntilExit()
        try await Task.sleep(for: .seconds(2))
    }

    static func iconSize() -> CGFloat {
        let size = try? run("""
        tell application "Finder" to return icon size of icon view options of window of desktop
        """)
        return CGFloat(size?.int32Value ?? 64)
    }

    /// Moves every item of every box to its cell. Returns the names that were
    /// not on the desktop any more.
    @discardableResult
    static func arrange(_ boxes: [DeskBox], on screen: NSScreen) throws -> [String] {
        let size = screen.frame.size
        let icon = iconSize()
        var lines: [String] = []
        var missing: [String] = []
        let present = Set(try items())
        for box in boxes {
            let names = box.items.filter { present.contains($0) }
            missing += box.items.filter { !present.contains($0) }
            let frame = CGRect(x: box.x * size.width, y: box.y * size.height,
                               width: box.width * size.width, height: box.height * size.height)
            for (name, point) in zip(names, BoxLayout.positions(count: names.count, in: frame, iconSize: icon)) {
                lines.append("set desktop position of item \(quoted(name)) of desktop to {\(Int(point.x)), \(Int(point.y))}")
            }
        }
        guard !lines.isEmpty else { return missing }
        try run("tell application \"Finder\"\n" + lines.joined(separator: "\n") + "\nend tell")
        return missing
    }

    private static func quoted(_ text: String) -> String {
        "\"" + text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    @discardableResult
    private static func run(_ source: String) throws -> NSAppleEventDescriptor {
        var error: NSDictionary?
        guard let script = NSAppleScript(source: source) else { throw Failure.script("Script no válido") }
        let result = script.executeAndReturnError(&error)
        if let error {
            let number = error[NSAppleScript.errorNumber] as? Int
            if number == -1743 {
                throw Failure.script("Alba no tiene permiso para controlar Finder. Actívalo en Ajustes del Sistema › Privacidad y seguridad › Automatización.")
            }
            throw Failure.script(error[NSAppleScript.errorMessage] as? String ?? "Finder no respondió")
        }
        return result
    }
}
