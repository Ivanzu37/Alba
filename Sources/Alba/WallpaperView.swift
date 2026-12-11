import AppKit
import SwiftUI
import AlbaKit

/// The wallpaper one screen shows now: the background of the desktop on that
/// screen. Changing desktops fades to that desktop's background.
struct DesktopWallpaper: View {
    let display: String

    var body: some View {
        let wallpaper = Library.shared.wallpaper(forDisplay: display)
        // Clickable widgets live in their own panels above the icons (WidgetPanels).
        WallpaperView(wallpaper: wallpaper, drawsInteractive: false)
            .id(wallpaper.id)
            .transition(.opacity)
    }
}

/// One background with its clock. `fixedDate` freezes the clock for snapshots and thumbnails.
struct WallpaperView: View {
    let wallpaper: Wallpaper
    var fixedDate: Date?
    var drawsInteractive = true

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Backdrop(wallpaper: wallpaper)
                ForEach(wallpaper.boxes) { box in
                    Frost(wallpaper: wallpaper, frame: box.frame(in: geometry.size), screen: geometry.size)
                }
                ForEach(wallpaper.widgets) { widget in
                    if drawsInteractive || !widget.kind.isInteractive {
                        WidgetView(widget: widget, wallpaper: wallpaper, frame: widget.frame(in: geometry.size),
                                   screen: geometry.size, fixedDate: fixedDate)
                    }
                }
                if wallpaper.showClock {
                    ClockView(wallpaper: wallpaper, fixedDate: fixedDate)
                        .fixedSize()
                        .position(x: geometry.size.width * wallpaper.clockX, // grid: ok the person places the clock
                                  y: geometry.size.height * wallpaper.clockY)
                }
            }
        }
        .ignoresSafeArea()
    }
}

extension Placed {
    func frame(in screen: CGSize) -> CGRect {
        CGRect(x: screen.width * x, y: screen.height * y, width: screen.width * width, height: screen.height * height)
    }
}

/// A frosted tray on the wallpaper, placed at `frame`. The frost is the wallpaper's
/// own backdrop blurred, not system glass: on the desktop, system glass samples
/// whatever is behind Alba's window and turns grey. Content goes in `content`.
struct Frost<Content: View>: View {
    let wallpaper: Wallpaper
    let frame: CGRect
    let screen: CGSize
    var content: Content

    init(wallpaper: Wallpaper, frame: CGRect, screen: CGSize, @ViewBuilder content: () -> Content = { EmptyView() }) {
        self.wallpaper = wallpaper
        self.frame = frame
        self.screen = screen
        self.content = content()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24)
        Backdrop(wallpaper: wallpaper)
            .frame(width: screen.width, height: screen.height)
            .blur(radius: 14)
            .offset(x: -frame.minX, y: -frame.minY) // grid: ok aligns the blurred copy with the wallpaper
            .frame(width: frame.width, height: frame.height, alignment: .topLeading)
            .overlay { Color.white.opacity(0.32) }
            .clipShape(shape)
            .overlay { shape.strokeBorder(.white.opacity(0.75), lineWidth: 1) }
            .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
            .overlay { content }
            .frame(width: frame.width, height: frame.height)
            .position(x: frame.midX, y: frame.midY) // grid: ok the person places each tray
    }
}

/// Stripes or a picture, without the clock. Also rendered to a file for the
/// real macOS wallpaper (lock screen, Mission Control).
struct Backdrop: View {
    let wallpaper: Wallpaper

    var body: some View {
        if wallpaper.background == .image, let image = NSImage(contentsOfFile: wallpaper.imagePath) {
            Image(nsImage: image)
                .resizable()
                .scaledToFill()
        } else {
            Stripes(light: Color(hex: wallpaper.stripeLight), dark: Color(hex: wallpaper.stripeDark), width: wallpaper.stripeWidth)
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

/// "VIERNES / 11 de diciembre" beside a large "21:31", on one baseline,
/// optionally on a Liquid Glass card. The time blurs into the next minute.
struct ClockView: View {
    let wallpaper: Wallpaper
    var fixedDate: Date?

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
        let size = wallpaper.clockSize
        let ink = Color(hex: wallpaper.ink)
        let rim = wallpaper.outline ? wallpaper.outlineWidth * size : 0
        return HStack(alignment: .lastTextBaseline, spacing: size * 0.1) {
            if wallpaper.showDate {
                VStack(alignment: .leading, spacing: size * 0.02) {
                    GlyphLabel(run: GlyphRun(text.weekday, size: size * 0.17, weight: .bold, tracking: size * 0.01),
                               style: .solid, ink: ink, rim: rim * 0.45)
                    GlyphLabel(run: GlyphRun(text.day, size: size * 0.24, weight: .semibold),
                               style: .solid, ink: ink, rim: rim * 0.45)
                }
            }
            GlyphLabel(run: GlyphRun(text.time, size: size, weight: .bold, tracking: -size * 0.02),
                       style: wallpaper.typeStyle, ink: ink.opacity(wallpaper.typeStyle == .solid ? 0.85 : 1), rim: rim)
                .id(text.time)
                .transition(.blurReplace)
        }
        .padding(.horizontal, wallpaper.glassBox ? size * 0.2 : 0)
        .padding(.vertical, wallpaper.glassBox ? size * 0.14 : 0)
        .background {
            if wallpaper.glassBox {
                Color.clear.glassEffect(.regular, in: .rect(cornerRadius: size * 0.22))
            }
        }
        .animation(.smooth(duration: 0.9), value: text)
    }
}
