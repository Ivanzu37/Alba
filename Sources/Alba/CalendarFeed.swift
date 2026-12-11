import AppKit
import EventKit

/// This month's events from Calendar and dated tasks from Reminders, read with
/// EventKit. Reloads when either app changes something and when the day changes.
@MainActor
@Observable
final class CalendarFeed {
    static let shared = CalendarFeed()

    struct Entry: Identifiable, Hashable {
        let id: String
        let title: String
        let date: Date
        let allDay: Bool
        let color: String
        let isTask: Bool
    }

    enum Access { case unknown, granted, denied }

    private(set) var access = Access.unknown
    private(set) var entries: [Entry] = []
    private(set) var today = Date.now

    @ObservationIgnored private let store = EKEventStore()
    @ObservationIgnored private var started = false

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale.current
        calendar.firstWeekday = 2
        return calendar
    }

    func start() {
        guard !started, !Snapshot.requested else { return }
        started = true
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { _ in
            Task { @MainActor in await CalendarFeed.shared.load() }
        }
        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { _ in
            Task { @MainActor in await CalendarFeed.shared.load() }
        }
        Task {
            let events = (try? await store.requestFullAccessToEvents()) ?? false
            let tasks = (try? await store.requestFullAccessToReminders()) ?? false
            access = events || tasks ? .granted : .denied
            await load()
        }
    }

    /// Opens Calendar, on that day when there is one. Showing the day goes through
    /// Calendar's AppleScript; without that permission Calendar still opens.
    static func open(_ day: Date?) {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") else { return }
        let parts = day.map { calendar.dateComponents([.year, .month, .day], from: $0) }
        NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration()) { _, _ in
            guard let parts, let year = parts.year, let month = parts.month, let date = parts.day else { return }
            let source = """
            set d to current date
            set day of d to 1
            set year of d to \(year)
            set month of d to \(month)
            set day of d to \(date)
            set time of d to 9 * hours
            tell application id "com.apple.iCal"
                switch view to day view
                view calendar at d
            end tell
            """
            DispatchQueue.main.async {
                var error: NSDictionary?
                NSAppleScript(source: source)?.executeAndReturnError(&error)
            }
        }
    }

    static func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Sample month for snapshots.
    func showSample() {
        let calendar = Self.calendar
        let start = calendar.date(from: DateComponents(year: 2026, month: 12, day: 1))!
        today = calendar.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 21, minute: 31))!
        func day(_ number: Int, _ title: String, _ color: String, task: Bool = false) -> Entry {
            Entry(id: title, title: title, date: calendar.date(byAdding: .day, value: number - 1, to: start)!,
                  allDay: true, color: color, isTask: task)
        }
        entries = [day(3, "Entrega diseño", "#E07A5F", task: true), day(11, "Clase de dibujo", "#3D85C6"),
                   day(15, "Examen de historia", "#E07A5F"), day(17, "Trabajo de inglés", "#81B29A", task: true),
                   day(19, "Examen de mates", "#E07A5F"), day(22, "Cena de Navidad", "#F2CC8F")]
        access = .granted
    }

    /// The month on screen, padded to whole weeks.
    static func grid(for date: Date) -> (month: Date, days: [Date]) {
        let calendar = Self.calendar
        let month = calendar.dateInterval(of: .month, for: date)!.start
        let weekday = (calendar.component(.weekday, from: month) - calendar.firstWeekday + 7) % 7
        let first = calendar.date(byAdding: .day, value: -weekday, to: month)!
        let count = calendar.range(of: .day, in: .month, for: month)!.count
        let weeks = Int(ceil(Double(weekday + count) / 7))
        return (month, (0..<(weeks * 7)).map { calendar.date(byAdding: .day, value: $0, to: first)! })
    }

    func load() async {
        today = .now
        guard access == .granted else { return }
        let days = Self.grid(for: today).days
        guard let start = days.first, let end = Self.calendar.date(byAdding: .day, value: 1, to: days.last!) else { return }

        let events = store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil))
            .map { event in
                Entry(id: event.calendarItemIdentifier + "\(event.startDate.timeIntervalSince1970)",
                      title: event.title ?? "", date: event.startDate, allDay: event.isAllDay,
                      color: Self.hex(event.calendar.cgColor), isTask: false)
            }
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: start, ending: end, calendars: nil)
        let tasks: [Entry] = await withCheckedContinuation { continuation in
            store.fetchReminders(matching: predicate) { reminders in
                let found = (reminders ?? []).compactMap { reminder -> Entry? in
                    guard let due = reminder.dueDateComponents, let date = Self.calendar.date(from: due) else { return nil }
                    return Entry(id: reminder.calendarItemIdentifier, title: reminder.title ?? "", date: date,
                                 allDay: due.hour == nil, color: Self.hex(reminder.calendar.cgColor), isTask: true)
                }
                continuation.resume(returning: found)
            }
        }
        entries = (events + tasks).sorted { $0.date < $1.date }
    }

    nonisolated private static func hex(_ color: CGColor?) -> String {
        guard let color, let rgb = NSColor(cgColor: color)?.usingColorSpace(.sRGB) else { return "#888888" }
        return String(format: "#%02X%02X%02X", Int(rgb.redComponent * 255), Int(rgb.greenComponent * 255), Int(rgb.blueComponent * 255))
    }
}
