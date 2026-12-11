import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// One window: a small copy of the screen to drag the clock into a free
/// spot between the widgets, then the clock and backdrop options.
struct SettingsView: View {
    static let windowID = "settings"

    @AppStorage(Look.Key.showClock) private var showClock = Look.showClock
    @AppStorage(Look.Key.showDate) private var showDate = Look.showDate
    @AppStorage(Look.Key.clockSize) private var clockSize = Look.clockSize
    @AppStorage(Look.Key.ink) private var ink = Look.ink
    @AppStorage(Look.Key.background) private var background = Look.background
    @AppStorage(Look.Key.stripeLight) private var stripeLight = Look.stripeLight
    @AppStorage(Look.Key.stripeDark) private var stripeDark = Look.stripeDark
    @AppStorage(Look.Key.stripeWidth) private var stripeWidth = Look.stripeWidth
    @AppStorage(Look.Key.imagePath) private var imagePath = Look.imagePath
    @AppStorage(Look.Key.syncWallpaper) private var syncWallpaper = Look.syncWallpaper

    var body: some View {
        Form {
            Section {
                ScreenPreview()
            } footer: {
                Text("Arrastra el reloj a un hueco libre entre tus widgets.")
                    .foregroundStyle(.secondary)
            }

            Section("Reloj") {
                Toggle("Mostrar reloj", isOn: $showClock)
                Toggle("Mostrar día y fecha", isOn: $showDate)
                    .disabled(!showClock)
                Slider(value: $clockSize, in: 80...280) { Text("Tamaño") }
                    .disabled(!showClock)
                ColorPicker("Color del texto", selection: $ink.color, supportsOpacity: false)
                    .disabled(!showClock)
            }

            Section("Fondo") {
                Picker("Tipo", selection: $background) {
                    ForEach(Background.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                if background == Background.stripes.rawValue {
                    ColorPicker("Raya clara", selection: $stripeLight.color, supportsOpacity: false)
                    ColorPicker("Raya oscura", selection: $stripeDark.color, supportsOpacity: false)
                    Slider(value: $stripeWidth, in: 3...40) { Text("Ancho de raya") }
                } else {
                    LabeledContent("Imagen") {
                        Button(imagePath.isEmpty ? "Elegir…" : "Cambiar…", action: chooseImage)
                    }
                }
                Toggle(isOn: $syncWallpaper) {
                    Text("Usar también como fondo de macOS")
                    Text("Lo verás igual en la pantalla de bloqueo y en Mission Control.")
                }
            }
        }
        .formStyle(.grouped)
        .fitsContent(max: 900)
        .frame(width: 520)
        .noInitialFocus()
        // The macOS wallpaper follows the backdrop a moment after the last change.
        .task(id: [background, stripeLight, stripeDark, String(stripeWidth), imagePath, String(syncWallpaper)]) {
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled && !Snapshot.requested { WallpaperSync.apply() }
        }
    }

    /// Copies the picture into Application Support, so moving or deleting the
    /// original does not blank the wallpaper.
    private func chooseImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.message = "Elige una imagen para el fondo"
        guard panel.runModal() == .OK, let source = panel.url else { return }
        let dir = URL.applicationSupportDirectory.appending(path: "Alba", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let copy = dir.appending(path: "imagen-\(Int(Date.now.timeIntervalSince1970)).\(source.pathExtension)")
        do {
            try FileManager.default.copyItem(at: source, to: copy)
        } catch {
            return
        }
        if !imagePath.isEmpty { try? FileManager.default.removeItem(atPath: imagePath) }
        imagePath = copy.path
    }
}

/// The main screen in miniature, live. Dragging anywhere moves the clock there.
struct ScreenPreview: View {
    @AppStorage(Look.Key.clockX) private var clockX = Look.clockX
    @AppStorage(Look.Key.clockY) private var clockY = Look.clockY

    private var screen: CGSize { NSScreen.main?.frame.size ?? CGSize(width: 1470, height: 956) } // grid: ok screen size fallback

    var body: some View {
        GeometryReader { geometry in
            let scale = geometry.size.width / screen.width
            WallpaperView()
                .frame(width: screen.width, height: screen.height)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
                .clipShape(.rect(cornerRadius: Space.sm))
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                    clockX = min(max(drag.location.x / geometry.size.width, 0.05), 0.95)
                    clockY = min(max(drag.location.y / geometry.size.height, 0.05), 0.95)
                })
        }
        .aspectRatio(screen.width / screen.height, contentMode: .fit)
        .padding(.vertical, Space.xs)
    }
}
