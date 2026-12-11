import AppKit
import ServiceManagement
import SwiftUI

// Alba: a wallpaper with a live clock, drawn behind the desktop widgets.
//   Alba                        the app (menu bar only, no Dock icon)
//   APP_SNAPSHOT=<dir> Alba     capture the wallpaper styles and every Settings section to PNGs, then quit (tools/snap.sh)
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
    @AppStorage(AppSetting.droplet) private var droplet = true

    var body: some View {
        let library = Library.shared
        Picker(library.currentDesktop?.title ?? "Fondo", selection: Binding(
            get: { library.current.id },
            set: { id in
                if let wallpaper = library.wallpapers.first(where: { $0.id == id }) {
                    library.use(wallpaper, on: library.currentDesktop)
                }
            })) {
            ForEach(library.wallpapers) { Text($0.name).tag($0.id) }
        }
        Button("Ajustes…") {
            openWindow(id: SettingsView.windowID)
            NSApp.activate()
        }
        .keyboardShortcut(",")
        Divider()
        Toggle("Mostrar fondo", isOn: $visible)
            .onChange(of: visible) { _, new in DesktopLayer.shared.isVisible = new }
        Toggle("Gota de cristal", isOn: $droplet)
            .onChange(of: droplet) { Droplet.shared.refresh() }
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
        Droplet.shared.refresh()
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                Droplet.shared.refresh()
                    }
        }
        if Self.isFirstLaunch {
            // A wallpaper should come back after a restart.
            try? SMAppService.mainApp.register()
            UserDefaults.standard.set(true, forKey: "launchedBefore")
            NSApp.activate()
        }
    }
}
