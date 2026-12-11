import AppKit
import SwiftUI
import AlbaKit

/// One saved background: what is behind the clock and how the clock looks.
/// The archive holds many; each macOS desktop shows one.
nonisolated struct Wallpaper: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var name = "Rayas crema"
    var background = Background.stripes
    var stripeLight = "#F5F1EA"
    var stripeDark = "#E8E1D6"
    var stripeWidth = 7.0
    var imagePath = ""
    var showClock = true
    var showDate = true
    // The clock starts in the open space right of a left-hand widget column, above a large photo widget.
    var clockX = 0.66
    var clockY = 0.24
    var clockSize = 170.0
    var ink = "#3F3A35"
    var typeStyle = TypeStyle.solid
    var outline = true
    var outlineWidth = 0.05
    var glassBox = false

    func duplicate(named name: String) -> Wallpaper {
        var copy = self
        copy.id = UUID()
        copy.name = name
        return copy
    }
}

nonisolated enum Background: String, Codable, CaseIterable, Identifiable, Sendable {
    case stripes, image
    var id: String { rawValue }
    var title: String {
        switch self {
        case .stripes: "Rayas"
        case .image: "Imagen"
        }
    }
}

nonisolated enum TypeStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case solid, glass, tinted
    var id: String { rawValue }
    var title: String {
        switch self {
        case .solid: "Sólida"
        case .glass: "Cristal"
        case .tinted: "Cristal tintado"
        }
    }
}

/// Settings that belong to the app, not to one background.
nonisolated enum AppSetting {
    static let syncWallpaper = "syncWallpaper"
    static let layerVisible = "layerVisible"
    static let droplet = "droplet"
    static let dropMotion = "dropMotion"

    static func bool(_ key: String, default value: Bool = true) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? value
    }
}

nonisolated extension Color {
    init(hex: String) {
        let rgb = Hex.rgb(hex) ?? (0.5, 0.5, 0.5)
        self.init(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue)
    }

    var hex: String {
        let color = NSColor(self).usingColorSpace(.sRGB) ?? .gray
        return Hex.string(red: color.redComponent, green: color.greenComponent, blue: color.blueComponent)
    }
}

nonisolated extension Binding where Value == String {
    /// A "#RRGGBB" value as a Color, for ColorPicker.
    var color: Binding<Color> {
        Binding<Color>(get: { Color(hex: wrappedValue) }, set: { wrappedValue = $0.hex })
    }
}
