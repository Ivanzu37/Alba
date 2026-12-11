import AppKit
import SwiftUI
import AlbaKit

/// Settings keys and their first values. The clock starts in the open space
/// to the right of the widget column, above the large photo.
enum Look {
    static let clockX = 0.66
    static let clockY = 0.24
    static let clockSize = 170.0
    static let showClock = true
    static let showDate = true
    static let ink = "#3F3A35"
    static let background = Background.stripes.rawValue
    static let stripeLight = "#F5F1EA"
    static let stripeDark = "#E8E1D6"
    static let stripeWidth = 7.0
    static let imagePath = ""
    static let syncWallpaper = true
    static let layerVisible = true

    enum Key {
        static let clockX = "clockX"
        static let clockY = "clockY"
        static let clockSize = "clockSize"
        static let showClock = "showClock"
        static let showDate = "showDate"
        static let ink = "ink"
        static let background = "background"
        static let stripeLight = "stripeLight"
        static let stripeDark = "stripeDark"
        static let stripeWidth = "stripeWidth"
        static let imagePath = "imagePath"
        static let syncWallpaper = "syncWallpaper"
        static let layerVisible = "layerVisible"
    }
}

enum Background: String, CaseIterable, Identifiable {
    case stripes, image
    var id: String { rawValue }
    var title: String {
        switch self {
        case .stripes: "Rayas"
        case .image: "Imagen"
        }
    }
}

extension Color {
    init(hex: String) {
        let rgb = Hex.rgb(hex) ?? (0.5, 0.5, 0.5)
        self.init(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue)
    }

    var hex: String {
        let color = NSColor(self).usingColorSpace(.sRGB) ?? .gray
        return Hex.string(red: color.redComponent, green: color.greenComponent, blue: color.blueComponent)
    }
}

extension Binding where Value == String {
    /// A "#RRGGBB" setting as a Color, for ColorPicker.
    var color: Binding<Color> {
        Binding<Color>(get: { Color(hex: wrappedValue) }, set: { wrappedValue = $0.hex })
    }
}
