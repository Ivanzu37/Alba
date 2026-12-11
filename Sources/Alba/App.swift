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
    }
}

/// The Settings window, owned by AppKit so the menu, a second launch of the app
/// (its menu bar icon can be hidden when the bar is full) and first launch can all open it.
@MainActor
enum SettingsWindow {
    private static var window: NSWindow?

    static func show() {
        if window == nil {
            let controller = NSHostingController(rootView: SettingsView()
                .overlay { if GridOverlay.enabled { GridOverlay() } })
            controller.sizingOptions = .preferredContentSize
            controller.sceneBridgingOptions = [.toolbars]
            let created = NSWindow(contentViewController: controller)
            created.styleMask = [.titled, .closable, .miniaturizable]
            created.title = "Ajustes de Alba"
            created.titleVisibility = .hidden
            created.isReleasedWhenClosed = false
            created.center()
            window = created
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}

struct MenuContent: View {
    @State private var visible = DesktopLayer.shared.isVisible
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @AppStorage(AppSetting.droplet) private var droplet = true

    var body: some View {
        let library = Library.shared
        Menu(library.currentDesktop?.title ?? "Fondo") {
            let current = library.current.id
            ForEach(library.wallpapers) { wallpaper in
                Button {
                    library.use(wallpaper, on: library.currentDesktop)
                } label: {
                    if wallpaper.id == current {
                        Label(wallpaper.name, systemImage: "checkmark")
                    } else {
                        Text(wallpaper.name)
                    }
                }
            }
        }
        if library.current.boxes.contains(where: { !$0.items.isEmpty }) {
            Button("Colocar carpetas en las cajas") {
                guard let screen = NSScreen.main else { return }
                _ = try? FinderDesktop.arrange(library.current.boxes, on: screen)
            }
        }
        Button("Ajustes…") { SettingsWindow.show() }
            .keyboardShortcut(",")
        if let release = Updater.shared.available {
            Button("Instalar Alba \(release.version)…") { Task { await Updater.shared.install(release) } }
        } else {
            Button("Buscar actualizaciones…") { Task { await Updater.shared.check(userInitiated: true) } }
        }
        Divider()
        Toggle("Mostrar fondo", isOn: $visible)
            .onChange(of: visible) { _, new in
                DesktopLayer.shared.isVisible = new
                WidgetPanels.shared.refresh()
            }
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
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        SettingsWindow.show()
        return false
    }

    static let isFirstLaunch = !UserDefaults.standard.bool(forKey: "launchedBefore")

    func applicationDidFinishLaunching(_ notification: Notification) {
        if Snapshot.requested {
            Snapshot.run()
            return
        }
        DesktopLayer.shared.refresh()
        WallpaperSync.apply()
        Droplet.shared.refresh()
        WidgetPanels.shared.start()
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                Droplet.shared.refresh()
                WidgetPanels.shared.refresh()
            }
        }
        Updater.shared.startAutomaticChecks()
        if Self.isFirstLaunch {
            // A wallpaper should come back after a restart.
            try? SMAppService.mainApp.register()
            UserDefaults.standard.set(true, forKey: "launchedBefore")
            SettingsWindow.show()
        }
    }
}
