import AppKit
import SwiftUI

/// Clickable widgets (music, calendar, weather) get their own small panel just above the desktop
/// icons and below every app window. The panel draws exactly the slice of the
/// wallpaper it covers, so it looks like part of the wallpaper.
/// Also starts the data feeds that the current widgets need.
@MainActor
final class WidgetPanels {
    static let shared = WidgetPanels()
    private var panels: [UUID: NSPanel] = [:]

    func start() {
        refresh()
        observe()
    }

    private func observe() {
        withObservationTracking {
            for screen in NSScreen.screens { _ = Library.shared.wallpaper(forDisplay: Desktops.displayID(screen)) }
        } onChange: {
            Task { @MainActor in
                WidgetPanels.shared.refresh()
                WidgetPanels.shared.observe()
            }
        }
    }

    func refresh() {
        let kinds = Set(Library.shared.wallpapers.flatMap { $0.widgets.map(\.kind) })
        if kinds.contains(.calendar) { CalendarFeed.shared.start() }
        if kinds.contains(.music) { NowPlaying.shared.start() }
        if kinds.contains(.weather) { WeatherFeed.shared.start() }

        var shown = Set<UUID>()
        if DesktopLayer.shared.isVisible {
            for screen in NSScreen.screens {
                let wallpaper = Library.shared.wallpaper(forDisplay: Desktops.displayID(screen))
                for widget in wallpaper.widgets where widget.kind.isInteractive {
                    shown.insert(widget.id)
                    show(widget, of: wallpaper, on: screen)
                }
            }
        }
        for (id, panel) in panels where !shown.contains(id) {
            panel.orderOut(nil)
            panels[id] = nil
        }
    }

    private func show(_ widget: DeskWidget, of wallpaper: Wallpaper, on screen: NSScreen) {
        let size = screen.frame.size
        let local = widget.frame(in: size)
        let rect = NSRect(x: screen.frame.minX + local.minX, y: screen.frame.maxY - local.maxY,
                          width: local.width, height: local.height)
        let panel = panels[widget.id] ?? makePanel()
        panel.setFrame(rect, display: false)
        panel.contentView = FirstClickHostingView(rootView:
            WidgetView(widget: widget, wallpaper: wallpaper, frame: local, screen: size)
                .frame(width: size.width, height: size.height)
                .offset(x: -local.minX, y: -local.minY) // grid: ok shows the slice of the screen this panel covers
                .frame(width: local.width, height: local.height, alignment: .topLeading)
                .clipped())
        panel.orderFront(nil)
        panels[widget.id] = panel
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isReleasedWhenClosed = false
        return panel
    }
}

/// Alba runs in the background, so a click on a panel would otherwise only
/// bring the panel forward; this lets the first click press the button.
private final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
