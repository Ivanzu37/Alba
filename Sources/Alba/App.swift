import AppKit
import ServiceManagement
import SwiftUI

// Alba: a wallpaper with a live clock, drawn behind the desktop widgets.
//   Alba                        the app (menu bar only, no Dock icon)
//   APP_SNAPSHOT=<dir> Alba     render the wallpaper and the Settings window to PNGs, then quit (tools/snap.sh)
//   APP_GRID=1 Alba             draw the 4 pt grid over Settings

@main
struct AlbaApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra("Alba", systemImage: "clock") {
            MenuContent()
        }

        Window("Ajustes de Alba", id: SettingsView.windowID) {
            SettingsView()
                .overlay { if GridOverlay.enabled { GridOverlay() } }
        }
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(AppDelegate.isFirstLaunch || Snapshot.requested ? .presented : .suppressed)
    }
}

struct MenuContent: View {
    @Environment(\.openWindow) private var openWindow
    @State private var visible = DesktopLayer.shared.isVisible
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Button("Ajustes…") {
            openWindow(id: SettingsView.windowID)
            NSApp.activate()
        }
        .keyboardShortcut(",")
        Toggle("Mostrar fondo", isOn: $visible)
            .keyboardShortcut("f")
            .onChange(of: visible) { _, new in DesktopLayer.shared.isVisible = new }
        Toggle("Abrir al iniciar sesión", isOn: $opensAtLogin)
            .onChange(of: opensAtLogin) { _, on in
                if on { try? SMAppService.mainApp.register() } else { try? SMAppService.mainApp.unregister() }
            }
        Divider()
        Button("Salir de Alba") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    static let isFirstLaunch = !UserDefaults.standard.bool(forKey: "launchedBefore")

    func applicationDidFinishLaunching(_ notification: Notification) {
        if Snapshot.requested {
            Snapshot.run()
            return
        }
        DesktopLayer.shared.refresh()
        WallpaperSync.apply()
        if Self.isFirstLaunch {
            // A wallpaper should come back after a restart.
            try? SMAppService.mainApp.register()
            UserDefaults.standard.set(true, forKey: "launchedBefore")
            NSApp.activate()
        }
    }
}
