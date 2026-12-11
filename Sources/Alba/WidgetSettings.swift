import SwiftUI

/// Settings › Widgets: add free text, Spotify or the month calendar to this
/// background, place them on the screen in miniature, and see what each needs.
struct WidgetSettings: View {
    @Binding var wallpaper: Wallpaper
    @State private var selected: UUID?

    var body: some View {
        Section {
            FramePreview(wallpaper: $wallpaper, items: \.widgets, selected: $selected)
            Menu("Añadir widget", systemImage: "plus") {
                ForEach(DeskWidget.Kind.allCases) { kind in
                    Button(kind.title, systemImage: kind.symbol) {
                        let widget = DeskWidget(kind: kind)
                        wallpaper.widgets.append(widget)
                        selected = widget.id
                    }
                }
            }
            .fixedSize()
        } footer: {
            Text("El de música muestra lo que suene en el Mac: Spotify (app o web), Música, YouTube… Arrastra un widget para moverlo y el punto de su esquina para cambiar el tamaño. Los widgets se guardan con este fondo.")
                .foregroundStyle(.secondary)
        }

        ForEach($wallpaper.widgets) { $widget in
            Section {
                switch widget.kind {
                case .text:
                    TextField("Texto", text: $widget.text, axis: .vertical)
                        .lineLimit(1...4)
                case .music:
                    MusicStatus()
                case .calendar:
                    CalendarStatus()
                case .weather:
                    WeatherStatus()
                }
                Button("Quitar widget", role: .destructive) {
                    wallpaper.widgets.removeAll { $0.id == widget.id }
                }
            } header: {
                Label(widget.kind.title, systemImage: widget.kind.symbol)
            }
        }
    }
}

private struct MusicStatus: View {
    var body: some View {
        let now = NowPlaying.shared
        LabeledContent("Ahora") {
            if !now.available {
                Text("No disponible en este macOS").foregroundStyle(.secondary)
            } else if let title = now.title {
                Text([title, now.artist, now.source].compactMap { $0 }.joined(separator: " · "))
                    .foregroundStyle(.secondary)
            } else {
                Text("Nada sonando").foregroundStyle(.secondary)
            }
        }
    }
}

private struct CalendarStatus: View {
    var body: some View {
        let feed = CalendarFeed.shared
        switch feed.access {
        case .denied:
            LabeledContent("Sin permiso para Calendario y Recordatorios") {
                Button("Abrir Privacidad", action: CalendarFeed.openPrivacySettings)
            }
        case .unknown:
            LabeledContent("Calendario", value: "Esperando permiso…")
        case .granted:
            let count = feed.entries.count
            LabeledContent("Este mes", value: count == 1 ? "1 evento o tarea" : "\(count) eventos y tareas")
        }
    }
}

private struct WeatherStatus: View {
    var body: some View {
        let weather = WeatherFeed.shared
        switch weather.access {
        case .denied:
            LabeledContent("Sin permiso de Localización") {
                Button("Abrir Privacidad", action: WeatherFeed.openPrivacySettings)
            }
        case .unknown:
            LabeledContent("Tiempo", value: "Esperando permiso de Localización…")
        case .granted:
            LabeledContent(weather.place ?? "Aquí", value: weather.temperature.map { "\(Int($0.rounded()))°" } ?? "Cargando…")
        }
    }
}

