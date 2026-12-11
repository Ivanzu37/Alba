import AppKit
import ApplicationServices
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

/// Settings: Reloj and Fondo edit the background of the desktop in front,
/// Archivo holds every saved background, Extras the drop and macOS.
struct SettingsView: View {
    @State private var tab = SettingsTab.clock
    /// A plain copy of the background being edited. Controls bind to it, never to
    /// the Library: SwiftUI may read a control's value off the main thread, and the
    /// Library belongs to the main actor. Changes go back to the Library on the main thread.
    @State private var draft = Library.shared.current

    var body: some View {
        let library = Library.shared
        Form {
            switch tab {
            case .clock: ClockSettings(wallpaper: $draft)
            case .style: StyleSettings(wallpaper: $draft)
            case .background: BackgroundSettings(wallpaper: $draft)
            case .boxes: BoxSettings(wallpaper: $draft)
            case .widgets: WidgetSettings(wallpaper: $draft)
            case .archive: ArchiveSettings()
            case .extras: ExtrasSettings()
            }
        }
        .formStyle(.grouped)
        .fitsContent(max: 820)
        .frame(width: 620)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Sección", selection: $tab) {
                    ForEach(SettingsTab.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
        }
        .toolbar(removing: .title)
        .noInitialFocus()
        .onChange(of: draft) { _, new in
            if new != library.current { library.current = new }
        }
        .onChange(of: library.current) { _, new in
            if new != draft { draft = new }
        }
        .onReceive(NotificationCenter.default.publisher(for: .showSettingsTab)) { note in
            if let next = note.object as? SettingsTab { tab = next }
        }
    }
}

enum SettingsTab: String, CaseIterable, Identifiable {
    case clock, style, background, boxes, widgets, archive, extras
    var id: String { rawValue }
    var title: String {
        switch self {
        case .clock: "Reloj"
        case .style: "Estilo"
        case .background: "Fondo"
        case .boxes: "Cajas"
        case .widgets: "Widgets"
        case .archive: "Archivo"
        case .extras: "Extras"
        }
    }
}

extension Notification.Name {
    static let showSettingsTab = Notification.Name("showSettingsTab")
}

/// The screen in miniature, and which background the desktop in front uses.
struct EditingHeader: View {
    @Binding var wallpaper: Wallpaper
    @State private var chosen = Library.shared.current.id

    var body: some View {
        let library = Library.shared
        Section {
            ScreenPreview(wallpaper: $wallpaper)
            Picker(library.currentDesktop?.title ?? "Este escritorio", selection: $chosen) {
                ForEach(library.wallpapers) { Text($0.name).tag($0.id) }
            }
        } footer: {
            Text("Arrastra el reloj a un hueco libre entre tus widgets.")
                .foregroundStyle(.secondary)
        }
        .onChange(of: chosen) { _, id in
            if id != wallpaper.id, let picked = library.wallpapers.first(where: { $0.id == id }) {
                library.use(picked, on: library.currentDesktop)
            }
        }
        .onChange(of: wallpaper.id) { _, id in chosen = id }
    }
}

struct ClockSettings: View {
    @Binding var wallpaper: Wallpaper

    var body: some View {
        EditingHeader(wallpaper: $wallpaper)
        Section("Reloj") {
            Toggle("Mostrar reloj", isOn: $wallpaper.showClock)
            Toggle("Mostrar día y fecha", isOn: $wallpaper.showDate)
                .disabled(!wallpaper.showClock)
            Slider(value: $wallpaper.clockSize, in: 80...280) { Text("Tamaño") }
                .disabled(!wallpaper.showClock)
        }
    }
}

struct StyleSettings: View {
    @Binding var wallpaper: Wallpaper

    var body: some View {
        EditingHeader(wallpaper: $wallpaper)
        Section("Letra") {
            Picker("Tipografía", selection: $wallpaper.typeStyle) {
                ForEach(TypeStyle.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            ColorPicker("Color del texto", selection: $wallpaper.ink.color, supportsOpacity: false)
            Toggle("Borde transparente", isOn: $wallpaper.outline)
            Slider(value: $wallpaper.outlineWidth, in: 0.02...0.12) { Text("Grosor del borde") }
                .disabled(!wallpaper.outline)
            Toggle("Caja de cristal detrás del texto", isOn: $wallpaper.glassBox)
        }
        .disabled(!wallpaper.showClock)
    }
}

struct BackgroundSettings: View {
    @Binding var wallpaper: Wallpaper

    var body: some View {
        EditingHeader(wallpaper: $wallpaper)
        Section("Fondo") {
            Picker("Tipo", selection: $wallpaper.background) {
                ForEach(Background.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            if wallpaper.background == .stripes {
                ColorPicker("Raya clara", selection: $wallpaper.stripeLight.color, supportsOpacity: false)
                ColorPicker("Raya oscura", selection: $wallpaper.stripeDark.color, supportsOpacity: false)
                Slider(value: $wallpaper.stripeWidth, in: 3...40) { Text("Ancho de raya") }
            } else {
                LabeledContent("Imagen") {
                    Button(wallpaper.imagePath.isEmpty ? "Elegir…" : "Cambiar…", action: chooseImage)
                }
            }
        }
    }

    /// Copies the picture into Application Support, so moving or deleting the
    /// original does not blank the wallpaper.
    private func chooseImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.message = "Elige una imagen para el fondo"
        guard panel.runModal() == .OK, let source = panel.url else { return }
        let copy = Library.folder.appending(path: "imagen-\(UUID().uuidString.prefix(8)).\(source.pathExtension)")
        guard (try? FileManager.default.copyItem(at: source, to: copy)) != nil else { return }
        wallpaper.imagePath = copy.path
    }
}

/// Every saved background as a card. Clicking one puts it on the desktop in front.
struct ArchiveSettings: View {
    private let library = Library.shared
    @State private var deleting: Wallpaper?
    @State private var renaming: Wallpaper?
    @State private var newName = ""

    var body: some View {
        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: Space.md)], spacing: Space.md) {
                ForEach(library.wallpapers) { wallpaper in
                    card(wallpaper)
                }
            }
            .padding(.vertical, Space.xs)
        } header: {
            HStack {
                Text("Fondos guardados")
                Spacer()
                Button("Nuevo fondo", systemImage: "plus") {
                    let fresh = library.add(Wallpaper(name: library.nextName("Fondo nuevo")))
                    library.use(fresh, on: library.currentDesktop)
                    NotificationCenter.default.post(name: .showSettingsTab, object: SettingsTab.background)
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
            }
        } footer: {
            Text("Haz clic en un fondo para ponerlo en \(library.currentDesktop?.title.lowercased() ?? "este escritorio"). Clic derecho para renombrar, duplicar o eliminar.")
                .foregroundStyle(.secondary)
        }
        .confirmationDialog("¿Eliminar «\(deleting?.name ?? "")»?", isPresented: .constant(deleting != nil), presenting: deleting) { wallpaper in
            Button("Eliminar", role: .destructive) { library.remove(wallpaper); deleting = nil }
            Button("Cancelar", role: .cancel) { deleting = nil }
        } message: { _ in
            Text("Los escritorios que lo usaban pasan al fondo principal.")
        }
        .alert("Renombrar fondo", isPresented: .constant(renaming != nil)) {
            TextField("Nombre", text: $newName)
            Button("Renombrar") {
                if let renaming, let index = library.wallpapers.firstIndex(where: { $0.id == renaming.id }),
                   !newName.trimmingCharacters(in: .whitespaces).isEmpty {
                    library.wallpapers[index].name = newName
                }
                renaming = nil
            }
            Button("Cancelar", role: .cancel) { renaming = nil }
        }
    }

    private func card(_ wallpaper: Wallpaper) -> some View {
        let selected = wallpaper.id == library.current.id
        let users = library.desktops(using: wallpaper).map { String($0.number) }
        return Button {
            library.use(wallpaper, on: library.currentDesktop)
        } label: {
            VStack(alignment: .leading, spacing: Space.xs) {
                Thumbnail(wallpaper: wallpaper)
                    .clipShape(.rect(cornerRadius: Space.sm))
                    .overlay {
                        RoundedRectangle(cornerRadius: Space.sm)
                            .strokeBorder(selected ? Color.accentColor : Color.secondary.opacity(0.3), lineWidth: selected ? 3 : 1)
                    }
                Text(wallpaper.name).lineLimit(1)
                Text(users.isEmpty ? "Sin escritorio" : "Escritorio " + users.joined(separator: ", "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Renombrar…") {
                newName = wallpaper.name
                renaming = wallpaper
            }
            Button("Usar como fondo principal") { library.fallback = wallpaper.id }
            Button("Duplicar") { library.add(wallpaper.duplicate(named: library.nextName(wallpaper.name))) }
            Divider()
            Button("Eliminar…", role: .destructive) { deleting = wallpaper }
                .disabled(library.wallpapers.count < 2)
        }
    }
}

/// A background in miniature, with the clock frozen.
struct Thumbnail: View {
    let wallpaper: Wallpaper
    private var screen: CGSize { NSScreen.main?.frame.size ?? CGSize(width: 1470, height: 956) } // grid: ok fallback screen

    var body: some View {
        GeometryReader { geometry in
            WallpaperView(wallpaper: wallpaper, fixedDate: .now)
                .frame(width: screen.width, height: screen.height)
                .scaleEffect(geometry.size.width / screen.width, anchor: .topLeading)
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
        }
        .aspectRatio(screen.width / screen.height, contentMode: .fit)
        .allowsHitTesting(false)
    }
}

struct ExtrasSettings: View {
    @AppStorage(AppSetting.droplet) private var droplet = true
    @AppStorage(AppSetting.dropMotion) private var motion = DropMotion.fade
    @AppStorage(AppSetting.syncWallpaper) private var syncWallpaper = true
    @AppStorage(Updater.autoCheckKey) private var autoUpdate = true
    @State private var trusted = AXIsProcessTrusted()
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Section {
            Toggle("Gota de cristal bajo el cursor", isOn: $droplet)
                .onChange(of: droplet) { Droplet.shared.refresh() }
            Picker("Movimiento", selection: $motion) {
                ForEach(DropMotion.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .disabled(!droplet)
            if droplet && !trusted {
                LabeledContent("Necesita permiso de Accesibilidad para ver carpetas y botones.") {
                    Button("Dar permiso…") { Droplet.requestAccess() }
                }
                .foregroundStyle(.secondary)
            }
        } header: {
            Text("Gota")
        } footer: {
            Text("Aparece al pasar por carpetas del escritorio y botones de la barra de menús.")
                .foregroundStyle(.secondary)
        }
        .task {
            while !Task.isCancelled && !trusted {
                try? await Task.sleep(for: .seconds(1))
                trusted = AXIsProcessTrusted()
            }
        }

        Section("macOS") {
            Toggle(isOn: $syncWallpaper) {
                Text("Usar también como fondo de macOS")
                Text("Lo verás igual en la pantalla de bloqueo y en Mission Control.")
            }
            .onChange(of: syncWallpaper) { WallpaperSync.apply() }
            Toggle("Abrir al iniciar sesión", isOn: $opensAtLogin)
                .onChange(of: opensAtLogin) { _, on in
                    if on { try? SMAppService.mainApp.register() } else { try? SMAppService.mainApp.unregister() }
                }
        }

        Section("Actualizaciones") {
            Toggle("Buscar actualizaciones cada día", isOn: $autoUpdate)
                .onChange(of: autoUpdate) { Updater.shared.startAutomaticChecks() }
            LabeledContent("Alba \(Updater.currentVersion)") {
                if let release = Updater.shared.available {
                    Button("Instalar \(release.version)") { Task { await Updater.shared.install(release) } }
                } else {
                    Button("Buscar ahora") { Task { await Updater.shared.check(userInitiated: true) } }
                        .disabled(Updater.shared.busy)
                }
            }
        }
    }
}

/// The main screen in miniature, live. Dragging anywhere moves the clock there.
struct ScreenPreview: View {
    @Binding var wallpaper: Wallpaper
    private var screen: CGSize { NSScreen.main?.frame.size ?? CGSize(width: 1470, height: 956) } // grid: ok fallback screen

    var body: some View {
        GeometryReader { geometry in
            WallpaperView(wallpaper: wallpaper)
                .frame(width: screen.width, height: screen.height)
                .scaleEffect(geometry.size.width / screen.width, anchor: .topLeading)
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
                .clipShape(.rect(cornerRadius: Space.sm))
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                    wallpaper.clockX = min(max(drag.location.x / geometry.size.width, 0.05), 0.95)
                    wallpaper.clockY = min(max(drag.location.y / geometry.size.height, 0.05), 0.95)
                })
        }
        .aspectRatio(screen.width / screen.height, contentMode: .fit)
        .padding(.vertical, Space.xs)
    }
}
