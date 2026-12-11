import AppKit
import CoreLocation
import MapKit

/// The weather where the Mac is, from Open-Meteo (free, no account, no key).
/// The location comes from Core Location; only coordinates rounded to about a
/// kilometre leave the Mac. Refreshes every half hour.
@MainActor
@Observable
final class WeatherFeed: NSObject, CLLocationManagerDelegate {
    static let shared = WeatherFeed()

    enum Access { case unknown, granted, denied }

    private(set) var access = Access.unknown
    private(set) var temperature: Double?
    private(set) var code: Int?
    private(set) var isDay = true
    private(set) var high: Double?
    private(set) var low: Double?
    private(set) var place: String?

    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private var started = false
    @ObservationIgnored private var location: CLLocation?
    @ObservationIgnored private var timer: Timer?

    func start() {
        guard !started, !Snapshot.requested else { return }
        started = true
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        manager.requestWhenInUseAuthorization()
        update(manager.authorizationStatus)
        timer = Timer.scheduledTimer(withTimeInterval: 30 * 60, repeats: true) { _ in
            Task { @MainActor in WeatherFeed.shared.manager.requestLocation() }
        }
    }

    /// Sample weather for snapshots.
    func showSample() {
        access = .granted
        temperature = 9
        code = 2
        high = 13
        low = 5
        place = "Madrid"
    }

    static func openWeatherApp() {
        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.weather") {
            NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    static func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices") {
            NSWorkspace.shared.open(url)
        }
    }

    private func update(_ status: CLAuthorizationStatus) {
        switch status {
        case .notDetermined: access = .unknown
        case .denied, .restricted: access = .denied
        default:
            access = .granted
            manager.requestLocation()
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in WeatherFeed.shared.update(status) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        Task { @MainActor in
            WeatherFeed.shared.location = last
            await WeatherFeed.shared.fetch()
            await WeatherFeed.shared.name(last)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

    private func fetch() async {
        guard let location else { return }
        let round = { (value: Double) in String(format: "%.2f", value) }
        var request = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        request.queryItems = [
            URLQueryItem(name: "latitude", value: round(location.coordinate.latitude)),
            URLQueryItem(name: "longitude", value: round(location.coordinate.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code,is_day"),
            URLQueryItem(name: "daily", value: "temperature_2m_max,temperature_2m_min"),
            URLQueryItem(name: "forecast_days", value: "1"),
            URLQueryItem(name: "timezone", value: "auto"),
        ]
        struct Reply: Decodable {
            struct Now: Decodable {
                let temperature_2m: Double
                let weather_code: Int
                let is_day: Int
            }
            struct Day: Decodable {
                let temperature_2m_max: [Double]
                let temperature_2m_min: [Double]
            }
            let current: Now
            let daily: Day
        }
        guard let url = request.url,
              let (data, _) = try? await URLSession.shared.data(from: url),
              let reply = try? JSONDecoder().decode(Reply.self, from: data) else { return }
        temperature = reply.current.temperature_2m
        code = reply.current.weather_code
        isDay = reply.current.is_day == 1
        high = reply.daily.temperature_2m_max.first
        low = reply.daily.temperature_2m_min.first
    }

    private func name(_ location: CLLocation) async {
        guard place == nil else { return }
        guard let request = MKReverseGeocodingRequest(location: location),
              let items = try? await request.mapItems else { return }
        place = items.first?.addressRepresentations?.cityName
    }
}
