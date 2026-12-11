import AppKit
import ApplicationServices
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

/// Settings: Reloj and Fondo edit the background of the desktop in front,
/// Archivo holds every saved background, Extras the drop and macOS.
struct SettingsView: View {
    static let windowID = "settings"
    @State private var tab = SettingsTab.clock

    var body: some View {
        Form {
            switch tab {
            case .clock: ClockSettings()
            case .style: StyleSettings()
            case .background: BackgroundSettings()
            case .archive: ArchiveSettings()
            case .extras: ExtrasSettings()
            }
        }
        .formStyle(.grouped)
        .fitsContent(max: 820)
        .frame(width: 540)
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
        .onReceive(NotificationCenter.default.publisher(for: .showSettingsTab)) { note in
            if let next = note.object as? SettingsTab { tab = next }
        }
    }
}

enum SettingsTab: String, CaseIterable, Identifiable {
    case clock, style, background, archive, extras
    var id: String { rawValue }
    var title: String {
        switch self {
        case .clock: "Reloj"
        case .style: "Estilo"
        case .background: "Fondo"
        case .archive: "Archivo"
        case .extras: "Extras"
        }
    }
}

extension Notification.Name {
    static let showSettingsTab = Notification.Name("showSettingsTab")
}

/// Which background the desktop in front uses, and a way to branch a new one off it.
struct EditingHeader: View {
    @Bindable private var library = Library.shared

    var body: some View {
        Section {
            ScreenPreview(wallpaper: $library.current)
            Picker(library.currentDesktop?.title ?? "Este escritorio", selection: assignment) {
                ForEach(library.wallpapers) { Text($0.name).tag($0.id) }
            }
        } footer: {
            Text("Arrastra el reloj a un hueco libre entre tus widgets.")
                .foregroundStyle(.secondary)
        }
    }

    private var assignment: Binding<UUID> {
        Binding(get: { library.current.id }, set: { id in
            if let wallpaper = library.wallpapers.first(where: { $0.id == id }) {
                library.use(wallpaper, on: library.currentDesktop)
            }
        })
    }
}

struct ClockSettings: View {
    @Bindable private var library = Library.shared

    var body: some View {
        EditingHeader()
        Section("Reloj") {
            Toggle("Mostrar reloj", isOn: $library.current.showClock)
            Toggle("Mostrar día y fecha", isOn: $library.current.showDate)
                .disabled(!library.current.showClock)
            Slider(value: $library.current.clockSize, in: 80...280) { Text("Tamaño") }
                .disabled(!library.current.showClock)
        }
    }
}

struct StyleSettings: View {
    @Bindable private var library = Library.shared

    var body: some View {
        EditingHeader()
        Section("Letra") {
            Picker("Tipografía", selection: $library.current.typeStyle) {
                ForEach(TypeStyle.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            ColorPicker("Color del texto", selection: $library.current.ink.color, supportsOpacity: false)
            Toggle("Borde transparente", isOn: $library.current.outline)
            Slider(value: $library.current.outlineWidth, in: 0.02...0.12) { Text("Grosor del borde") }
                .disabled(!library.current.outline)
            Toggle("Caja de cristal detrás del texto", isOn: $library.current.glassBox)
        }
        .disabled(!library.current.showClock)
    }
}

struct BackgroundSettings: View {
    @Bindable private var library = Library.shared

    var body: some View {
        EditingHeader()
        Section("Fondo") {
            Picker("Tipo", selection: $library.current.background) {
                ForEach(Background.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            if library.current.background == .stripes {
                ColorPicker("Raya clara", selection: $library.current.stripeLight.color, supportsOpacity: false)
                ColorPicker("Raya oscura", selection: $library.current.stripeDark.color, supportsOpacity: false)
                Slider(value: $library.current.stripeWidth, in: 3...40) { Text("Ancho de raya") }
            } else {
                LabeledContent("Imagen") {
                    Button(library.current.imagePath.isEmpty ? "Elegir…" : "Cambiar…", action: chooseImage)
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
        library.current.imagePath = copy.path
    }
}

/// Every saved background as a card. Clicking one puts it on the desktop in front.
struct ArchiveSettings: View {
    @Bindable private var library = Library.shared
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
