import AppKit
import SwiftUI
import AlbaKit

/// The whole wallpaper for one screen: the backdrop and the live clock.
/// `fixedDate` freezes the clock for snapshots.
struct WallpaperView: View {
    var fixedDate: Date?

    @AppStorage(Look.Key.clockX) private var clockX = Look.clockX
    @AppStorage(Look.Key.clockY) private var clockY = Look.clockY
    @AppStorage(Look.Key.clockSize) private var clockSize = Look.clockSize
    @AppStorage(Look.Key.showClock) private var showClock = Look.showClock
    @AppStorage(Look.Key.showDate) private var showDate = Look.showDate
    @AppStorage(Look.Key.ink) private var ink = Look.ink

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Backdrop()
                if showClock {
                    ClockView(fixedDate: fixedDate, size: clockSize, ink: Color(hex: ink), showDate: showDate)
                        .fixedSize()
                        .position(x: geometry.size.width * clockX, y: geometry.size.height * clockY) // grid: ok the person places the clock
                }
            }
        }
        .ignoresSafeArea()
    }
}

/// Stripes or a picture, without the clock. Also rendered to a file for the
/// real macOS wallpaper (lock screen, Mission Control).
struct Backdrop: View {
    @AppStorage(Look.Key.background) private var background = Look.background
    @AppStorage(Look.Key.stripeLight) private var light = Look.stripeLight
    @AppStorage(Look.Key.stripeDark) private var dark = Look.stripeDark
    @AppStorage(Look.Key.stripeWidth) private var stripeWidth = Look.stripeWidth
    @AppStorage(Look.Key.imagePath) private var imagePath = Look.imagePath

    var body: some View {
        if background == Background.image.rawValue, let image = NSImage(contentsOfFile: imagePath) {
            Image(nsImage: image)
                .resizable()
                .scaledToFill()
        } else {
            Stripes(light: Color(hex: light), dark: Color(hex: dark), width: stripeWidth)
        }
    }
}

/// Vertical stripes like a cotton shirt: a wide light band, a narrower dark one.
struct Stripes: View {
    var light: Color
    var dark: Color
    var width: Double

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(light))
            let band = max(width, 2)
            let darkBand = band * 0.8
            var x = band
            while x < size.width {
                context.fill(Path(CGRect(x: x, y: 0, width: darkBand, height: size.height)), with: .color(dark))
                x += band + darkBand
            }
        }
    }
}

/// "VIERNES / 11 de diciembre" beside a large "21:31", sharing one baseline.
/// The minute digits roll over when the time changes.
struct ClockView: View {
    var fixedDate: Date?
    var size: Double
    var ink: Color
    var showDate: Bool

    var body: some View {
        if let fixedDate {
            face(ClockText(date: fixedDate))
        } else {
            TimelineView(.everyMinute) { context in
                face(ClockText(date: context.date))
            }
        }
    }

    private func face(_ text: ClockText) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: size * 0.1) {
            if showDate {
                VStack(alignment: .leading, spacing: 0) {
                    Text(text.weekday)
                        .font(.system(size: size * 0.17, weight: .bold, design: .serif))
                        .tracking(size * 0.01)
                    Text(text.day)
                        .font(.system(size: size * 0.24, weight: .semibold, design: .serif))
                }
            }
            Text(text.time)
                .font(.system(size: size, weight: .bold, design: .serif))
                .tracking(-size * 0.02)
                .monospacedDigit()
                .contentTransition(.numericText())
                .opacity(0.85)
        }
        .foregroundStyle(ink)
        .lineLimit(1)
        .animation(.smooth(duration: 0.9), value: text)
    }
}
