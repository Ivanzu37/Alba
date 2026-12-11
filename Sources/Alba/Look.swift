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
    var boxes: [DeskBox] = []

    func duplicate(named name: String) -> Wallpaper {
        var copy = self
        copy.id = UUID()
        copy.name = name
        copy.boxes = boxes.map { var box = $0; box.id = UUID(); return box }
        return copy
    }
}

/// Reads any saved background, also those written before a field existed:
/// a missing key takes its default instead of failing the whole archive.
nonisolated extension Wallpaper {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Wallpaper()
        func value<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            (try? c.decodeIfPresent(T.self, forKey: key)) ?? fallback
        }
        id = value(.id, d.id)
        name = value(.name, d.name)
        background = value(.background, d.background)
        stripeLight = value(.stripeLight, d.stripeLight)
        stripeDark = value(.stripeDark, d.stripeDark)
        stripeWidth = value(.stripeWidth, d.stripeWidth)
        imagePath = value(.imagePath, d.imagePath)
        showClock = value(.showClock, d.showClock)
        showDate = value(.showDate, d.showDate)
        clockX = value(.clockX, d.clockX)
        clockY = value(.clockY, d.clockY)
        clockSize = value(.clockSize, d.clockSize)
        ink = value(.ink, d.ink)
        typeStyle = value(.typeStyle, d.typeStyle)
        outline = value(.outline, d.outline)
        outlineWidth = value(.outlineWidth, d.outlineWidth)
        glassBox = value(.glassBox, d.glassBox)
        boxes = value(.boxes, d.boxes)
    }
}

/// A glass box drawn on the wallpaper that holds desktop folders. Its frame is
/// a fraction of the screen, from the top left; `items` are names of desktop items.
nonisolated struct DeskBox: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var title = "Caja"
    var x = 0.4
    var y = 0.56
    var width = 0.2
    var height = 0.26
    var items: [String] = []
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
