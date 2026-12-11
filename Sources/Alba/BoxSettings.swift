import AppKit
import SwiftUI

/// Settings › Cajas: draw boxes on the screen in miniature, pick the desktop
/// folders each one holds, and have Finder move them in.
struct BoxSettings: View {
    @Binding var wallpaper: Wallpaper
    @State private var selected: UUID?
    @State private var desktop: [String] = []
    @State private var placesFreely: Bool?
    @State private var message: String?
    @State private var iconsHidden = FinderDesktop.iconsHidden

    var body: some View {
        Section {
            FramePreview(wallpaper: $wallpaper, items: \.boxes, selected: $selected)
            HStack {
                Button("Nueva caja", systemImage: "plus", action: addBox)
                Spacer()
                Button("Colocar carpetas", action: arrange)
                    .buttonStyle(.borderedProminent)
                    .disabled(placesFreely == false || !wallpaper.boxes.contains { !$0.items.isEmpty })
            }
        } footer: {
            Text(message ?? "Arrastra una caja para moverla y el punto de su esquina para cambiar el tamaño. Las cajas se guardan con este fondo; su nombre solo se ve aquí.")
                .foregroundStyle(.secondary)
        }
        .task { refresh() }

        if iconsHidden {
            Section {
                LabeledContent {
                    Button("Abrir Escritorio y Dock", action: FinderDesktop.openDesktopSettings)
                } label: {
                    Text("Los iconos del escritorio están ocultos")
                    Text("Activa «Mostrar elementos › En el escritorio» para que las carpetas se vean dentro de sus cajas.")
                }
            }
        }

        if placesFreely == false {
            Section {
                LabeledContent {
                    Button("Usar «Ninguno» y reiniciar Finder") {
                        Task {
                            do { try await FinderDesktop.allowFreePlacement() } catch { message = error.localizedDescription }
                            refresh()
                        }
                    }
                } label: {
                    Text("Finder ordena el escritorio solo")
                    Text("Para que las carpetas se queden en sus cajas, «Ordenar por» del escritorio tiene que estar en «Ninguno». Finder se reinicia una vez para aplicarlo.")
                }
            }
        }

        ForEach($wallpaper.boxes) { $box in
            Section {
                TextField("Nombre", text: $box.title)
                ForEach(box.items, id: \.self) { name in
                    LabeledContent(name) {
                        Button("Quitar", systemImage: "minus.circle") { box.items.removeAll { $0 == name } }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                    }
                }
                HStack {
                    Menu("Añadir carpeta") {
                        ForEach(unboxed, id: \.self) { name in
                            Button(name) { box.items.append(name) }
                        }
                    }
                    .fixedSize()
                    .disabled(unboxed.isEmpty)
                    Spacer()
                    Button("Eliminar caja", role: .destructive) {
                        wallpaper.boxes.removeAll { $0.id == box.id }
                    }
                }
            } header: {
                Text(box.title.isEmpty ? "Caja" : box.title)
            }
        }
    }

    /// Desktop items not yet in any box of this background.
    private var unboxed: [String] {
        let taken = Set(wallpaper.boxes.flatMap(\.items))
        return desktop.filter { !taken.contains($0) }
    }

    private func addBox() {
        var box = DeskBox(title: "Caja \(wallpaper.boxes.count + 1)")
        let shift = Double(wallpaper.boxes.count) * 0.04
        box.x = min(box.x + shift, 1 - box.width)
        box.y = min(box.y + shift, 1 - box.height)
        wallpaper.boxes.append(box)
        selected = box.id
    }

    private func arrange() {
        guard let screen = NSScreen.main else { return }
        perform {
            let missing = try FinderDesktop.arrange(wallpaper.boxes, on: screen)
            message = missing.isEmpty ? "Carpetas colocadas." : "Ya no están en el escritorio: " + missing.joined(separator: ", ") + "."
        }
    }

    private func refresh() {
        iconsHidden = FinderDesktop.iconsHidden
        perform {
            desktop = try FinderDesktop.items()
            placesFreely = try FinderDesktop.placesFreely()
        }
    }

    private func perform(_ work: () throws -> Void) {
        do {
            try work()
        } catch {
            message = error.localizedDescription
        }
    }
}

/// The screen in miniature with each item outlined (boxes or widgets): drag one
/// to move it, drag the dot on its corner to resize it.
struct FramePreview<Item: Placed>: View {
    @Binding var wallpaper: Wallpaper
    let items: WritableKeyPath<Wallpaper, [Item]>
    @Binding var selected: UUID?
    @State private var start: Item?
    private var screen: CGSize { NSScreen.main?.frame.size ?? CGSize(width: 1470, height: 956) } // grid: ok fallback screen

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack(alignment: .topLeading) {
                WallpaperView(wallpaper: wallpaper)
                    .frame(width: screen.width, height: screen.height)
                    .scaleEffect(size.width / screen.width, anchor: .topLeading)
                    .frame(width: size.width, height: size.height, alignment: .topLeading)
                    .allowsHitTesting(false)
                ForEach($wallpaper[dynamicMember: items]) { $item in
                    outline($item, in: size)
                }
            }
            .clipShape(.rect(cornerRadius: Space.sm))
        }
        .aspectRatio(screen.width / screen.height, contentMode: .fit)
        .padding(.vertical, Space.xs)
    }

    private func outline(_ item: Binding<Item>, in size: CGSize) -> some View {
        let current = item.wrappedValue
        let frame = CGRect(x: current.x * size.width, y: current.y * size.height,
                           width: current.width * size.width, height: current.height * size.height)
        let isSelected = selected == current.id
        return RoundedRectangle(cornerRadius: Space.xs)
            .strokeBorder(isSelected ? Color.accentColor : .white.opacity(0.8), lineWidth: isSelected ? 2 : 1)
            .contentShape(.rect)
            .frame(width: frame.width, height: frame.height)
            .overlay(alignment: .bottomTrailing) {
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: Space.md, height: Space.md)
                    .offset(x: Space.xs, y: Space.xs) // grid: ok the handle straddles the corner
                    .highPriorityGesture(DragGesture(minimumDistance: 0)
                        .onChanged { drag in
                            let origin = begin(item)
                            item.wrappedValue.width = min(max(origin.width + drag.translation.width / size.width, 0.06), 1 - origin.x)
                            item.wrappedValue.height = min(max(origin.height + drag.translation.height / size.height, 0.06), 1 - origin.y)
                        }
                        .onEnded { _ in start = nil })
            }
            .offset(x: frame.minX, y: frame.minY) // grid: ok follows the item on screen
            .gesture(DragGesture(minimumDistance: 1)
                .onChanged { drag in
                    let origin = begin(item)
                    item.wrappedValue.x = min(max(origin.x + drag.translation.width / size.width, 0), 1 - origin.width)
                    item.wrappedValue.y = min(max(origin.y + drag.translation.height / size.height, 0), 1 - origin.height)
                }
                .onEnded { _ in start = nil })
            .onTapGesture { selected = current.id }
    }

    /// The item as it was when the drag began.
    private func begin(_ item: Binding<Item>) -> Item {
        if let start, start.id == item.wrappedValue.id { return start }
        start = item.wrappedValue
        selected = item.wrappedValue.id
        return item.wrappedValue
    }
}
