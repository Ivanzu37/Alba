import AppKit
import SwiftUI
import AlbaKit

/// A widget on its frosted tray.
struct WidgetView: View {
    let widget: DeskWidget
    let wallpaper: Wallpaper
    let frame: CGRect
    let screen: CGSize
    var fixedDate: Date?

    var body: some View {
        Frost(wallpaper: wallpaper, frame: frame, screen: screen) {
            let ink = Color(hex: wallpaper.ink)
            switch widget.kind {
            case .text: TextCard(text: widget.text, ink: ink, size: frame.size)
            case .music: MusicCard(ink: ink, size: frame.size)
            case .calendar: CalendarCard(ink: ink, size: frame.size, fixedDate: fixedDate)
            case .weather: WeatherCard(ink: ink, size: frame.size)
            }
        }
    }
}

/// The weather now: sky, temperature, today's high and low, and the place.
struct WeatherCard: View {
    let ink: Color
    let size: CGSize

    var body: some View {
        let weather = WeatherFeed.shared
        let unit = min(size.height, size.width * 0.5)
        let sky = WeatherCode.describe(weather.code ?? -1, isDay: weather.isDay)
        HStack(spacing: unit * 0.14) {
            Image(systemName: sky.symbol)
                .symbolRenderingMode(.multicolor)
                .font(.system(size: unit * 0.44))
                .shadow(color: ink.opacity(0.35), radius: 1.5)
                .frame(width: unit * 0.56)
            VStack(alignment: .leading, spacing: unit * 0.02) {
                Text(weather.temperature.map { "\(Int($0.rounded()))°" } ?? "–°")
                    .font(.system(size: unit * 0.4, weight: .semibold, design: .serif))
                Text(weather.access == .denied ? "Sin permiso de ubicación" : sky.text)
                    .font(.system(size: unit * 0.13, weight: .medium))
                if let high = weather.high, let low = weather.low {
                    Text("Máx. \(Int(high.rounded()))° · Mín. \(Int(low.rounded()))°")
                        .font(.system(size: unit * 0.11))
                        .foregroundStyle(ink.opacity(0.6))
                }
                if let place = weather.place {
                    Text(place)
                        .font(.system(size: unit * 0.11))
                        .foregroundStyle(ink.opacity(0.6))
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            Spacer(minLength: 0)
        }
        .foregroundStyle(ink)
        .padding(unit * 0.14)
        .frame(width: size.width, height: size.height)
        .contentShape(.rect)
        .onTapGesture { WeatherFeed.openWeatherApp() }
    }
}

/// Free text, as large as the tray allows.
struct TextCard: View {
    let text: String
    let ink: Color
    let size: CGSize

    var body: some View {
        Text(text)
            .font(.system(size: size.height * 0.5, weight: .medium, design: .serif))
            .minimumScaleFactor(0.05)
            .lineLimit(4)
            .multilineTextAlignment(.center)
            .foregroundStyle(ink)
            .padding(size.height * 0.16)
            .frame(width: size.width, height: size.height)
    }
}

/// What plays on the Mac (Spotify app or web, Music, a browser): cover, song,
/// artist and the player, with previous, play/pause and next.
struct MusicCard: View {
    let ink: Color
    let size: CGSize

    var body: some View {
        let now = NowPlaying.shared
        let inset = min(size.height * 0.14, Space.lg)
        let cover = size.height - inset * 2
        HStack(spacing: inset) {
            Group {
                if let artwork = now.artwork {
                    Image(nsImage: artwork).resizable().scaledToFill()
                } else {
                    Image(systemName: "music.note")
                        .font(.system(size: cover * 0.4))
                        .foregroundStyle(ink.opacity(0.5))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(ink.opacity(0.08))
                }
            }
            .frame(width: cover, height: cover)
            .clipShape(.rect(cornerRadius: cover * 0.16))

            VStack(alignment: .leading, spacing: cover * 0.04) {
                Text(now.title ?? (now.available ? "Nada sonando" : "No disponible en este macOS"))
                    .font(.system(size: cover * 0.2, weight: .semibold))
                Text([now.artist, now.source].compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: cover * 0.16))
                    .foregroundStyle(ink.opacity(0.6))
                Spacer(minLength: 0)
                HStack(spacing: cover * 0.22) {
                    control("backward.fill", now.previous)
                    control(now.playing ? "pause.fill" : "play.fill", now.playPause)
                    control("forward.fill", now.next)
                }
                .font(.system(size: cover * 0.2))
            }
            .lineLimit(1)
            .foregroundStyle(ink)
            .padding(.vertical, cover * 0.06)
            Spacer(minLength: 0)
        }
        .padding(inset)
        .frame(width: size.width, height: size.height)
    }

    private func control(_ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .contentTransition(.symbolEffect(.replace))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// The month in a grid starting on Monday: today marked, a coloured dot per
/// event or task, and the next things coming up when the tray is tall enough.
struct CalendarCard: View {
    let ink: Color
    let size: CGSize
    var fixedDate: Date?

    var body: some View {
        let feed = CalendarFeed.shared
        let calendar = CalendarFeed.calendar
        let today = fixedDate ?? feed.today
        let grid = CalendarFeed.grid(for: today)
        let rows = grid.days.count / 7
        let inset = min(size.width, size.height) * 0.07
        let cell = (size.width - inset * 2) / 7
        let gridHeight = cell * 0.9 * CGFloat(rows + 1)
        let header = cell * 0.9
        let roomForList = size.height - inset * 2 - header - gridHeight
        let byDay = Dictionary(grouping: feed.entries) { calendar.startOfDay(for: $0.date) }

        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(grid.month.formatted(.dateTime.month(.wide)).capitalized)
                    .font(.system(size: header * 0.62, weight: .semibold, design: .serif))
                Spacer()
                Text(grid.month.formatted(.dateTime.year()))
                    .font(.system(size: header * 0.4))
                    .foregroundStyle(ink.opacity(0.55))
            }
            .frame(height: header)

            Grid(horizontalSpacing: 0, verticalSpacing: 0) {
                GridRow {
                    ForEach(Array(weekdays(calendar).enumerated()), id: \.offset) { _, letter in
                        Text(letter)
                            .font(.system(size: cell * 0.26, weight: .semibold))
                            .foregroundStyle(ink.opacity(0.5))
                            .frame(width: cell, height: cell * 0.9)
                    }
                }
                ForEach(0..<rows, id: \.self) { row in
                    GridRow {
                        ForEach(0..<7, id: \.self) { column in
                            let day = grid.days[row * 7 + column]
                            dayCell(day, entries: byDay[calendar.startOfDay(for: day)] ?? [],
                                    inMonth: calendar.isDate(day, equalTo: grid.month, toGranularity: .month),
                                    isToday: calendar.isDate(day, inSameDayAs: today), cell: cell)
                        }
                    }
                }
            }

            if roomForList > cell * 0.8 {
                upcoming(feed.entries.filter { $0.date >= calendar.startOfDay(for: today) },
                         lines: Int(roomForList / (cell * 0.55)), cell: cell)
                    .padding(.top, cell * 0.2)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(ink)
        .padding(inset)
        .frame(width: size.width, height: size.height, alignment: .top)
        .contentShape(.rect)
        .onTapGesture { CalendarFeed.open(nil) }
        .overlay {
            if feed.access == .denied {
                Text("Sin permiso para el calendario")
                    .font(.system(size: cell * 0.28))
                    .foregroundStyle(ink.opacity(0.6))
            }
        }
    }

    private func weekdays(_ calendar: Calendar) -> [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        return (0..<7).map { symbols[(calendar.firstWeekday - 1 + $0) % 7].uppercased() }
    }

    private func dayCell(_ day: Date, entries: [CalendarFeed.Entry], inMonth: Bool, isToday: Bool, cell: CGFloat) -> some View {
        VStack(spacing: cell * 0.04) {
            Text(day.formatted(.dateTime.day()))
                .font(.system(size: cell * 0.32, weight: isToday ? .bold : .regular))
                .foregroundStyle(isToday ? Color.white : ink.opacity(inMonth ? 1 : 0.3))
                .frame(width: cell * 0.62, height: cell * 0.62)
                .background { if isToday { Circle().fill(ink) } }
            HStack(spacing: cell * 0.05) {
                ForEach(entries.prefix(3)) { entry in
                    Circle().fill(Color(hex: entry.color)).frame(width: cell * 0.09, height: cell * 0.09)
                }
            }
            .frame(height: cell * 0.09)
        }
        .frame(width: cell, height: cell * 0.9)
        .contentShape(.rect)
        .onTapGesture { CalendarFeed.open(day) }
    }

    private func upcoming(_ entries: [CalendarFeed.Entry], lines: Int, cell: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: cell * 0.12) {
            ForEach(entries.prefix(max(lines, 0))) { entry in
                HStack(spacing: cell * 0.16) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color(hex: entry.color))
                        .frame(width: cell * 0.07, height: cell * 0.34)
                    Text(entry.date.formatted(.dateTime.day().month(.abbreviated)))
                        .font(.system(size: cell * 0.24, weight: .semibold))
                        .frame(width: cell * 1.1, alignment: .leading)
                    if entry.isTask {
                        Image(systemName: "circle").font(.system(size: cell * 0.2))
                    }
                    Text(entry.title)
                        .font(.system(size: cell * 0.26))
                        .lineLimit(1)
                }
                .contentShape(.rect)
                .onTapGesture { CalendarFeed.open(entry.date) }
            }
        }
    }
}
