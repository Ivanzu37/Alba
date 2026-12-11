import AppKit
import ApplicationServices
import SwiftUI

/// A drop of Liquid Glass that slides onto the desktop folder or menu bar
/// button under the cursor and melts away when the cursor leaves it.
/// Needs Accessibility to know what is under the cursor.
@MainActor
@Observable
final class Droplet {
    static let shared = Droplet()

    /// The last element under the cursor, in screen points from the top left of
    /// the main screen. Kept while the drop fades out, so it melts where it was.
    private(set) var target: CGRect?
    private(set) var visible = false
    /// Changes with every new element in fade mode, so the old drop and the new one cross-fade.
    private(set) var generation = 0

    @ObservationIgnored private var windows: [NSWindow] = []
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var lastPoint: CGPoint?
    @ObservationIgnored private var probing = false
    @ObservationIgnored private let probe = ElementProbe()
    @ObservationIgnored private var hiding: Task<Void, Never>?

    static func requestAccess() {
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    func refresh() {
        stop()
        guard AppSetting.bool(AppSetting.droplet) else { return }
        for screen in NSScreen.screens {
            let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            window.ignoresMouseEvents = true
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: DropletView(screen: Self.topLeftFrame(of: screen)))
            window.orderFrontRegardless()
            windows.append(window)
        }
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { _ in
            MainActor.assumeIsolated { Droplet.shared.tick() }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        windows.forEach { $0.orderOut(nil) }
        windows = []
        target = nil
        visible = false
    }

    private func tick() {
        let point = Self.topLeft(NSEvent.mouseLocation)
        guard point != lastPoint, !probing, AXIsProcessTrusted() else { return }
        lastPoint = point
        probing = true
        let probe = probe
        Task.detached(priority: .userInitiated) {
            let rect = probe.target(at: point)
            await MainActor.run {
                Droplet.shared.probing = false
                Droplet.shared.update(rect)
            }
        }
    }

    private func update(_ rect: CGRect?) {
        guard let rect else {
            // Crossing the gap between two buttons must not blink the drop off and on.
            guard visible, hiding == nil else { return }
            hiding = Task {
                try? await Task.sleep(for: .milliseconds(150))
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 0.45)) { visible = false }
                hiding = nil
            }
            return
        }
        hiding?.cancel()
        hiding = nil
        guard !visible || rect != target else { return }
        if !visible {
            target = rect
            generation += 1
            withAnimation(.easeOut(duration: 0.3)) { visible = true }
        } else if DropMotion.current == .slide {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.88)) { target = rect }
        } else {
            withAnimation(.easeInOut(duration: 0.35)) {
                target = rect
                generation += 1
            }
        }
    }

    private static var mainHeight: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }

    static func topLeft(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x, y: mainHeight - point.y)
    }

    static func topLeftFrame(of screen: NSScreen) -> CGRect {
        CGRect(x: screen.frame.minX, y: mainHeight - screen.frame.maxY, width: screen.frame.width, height: screen.frame.height)
    }
}

/// Asks the Accessibility tree what is under a point. Off the main thread:
/// each question is a round trip to another app.
private nonisolated final class ElementProbe: Sendable {
    func target(at point: CGPoint) -> CGRect? {
        let system = AXUIElementCreateSystemWide()
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &hit) == .success,
              var element = hit else { return nil }
        for _ in 0..<4 {
            switch string(element, kAXRoleAttribute) {
            case "AXMenuBarItem":
                return frame(element)
            case "AXImage" where isDesktop(element):
                return frame(element)
            default:
                guard let parent = parent(element) else { return nil }
                element = parent
            }
        }
        return nil
    }

    /// Desktop icons are images in Finder's desktop scroll area, outside any window.
    /// Hidden icons (Desktop & Dock > Show items on desktop off) still answer, so those are skipped.
    private func isDesktop(_ element: AXUIElement) -> Bool {
        let hidden = UserDefaults(suiteName: "com.apple.WindowManager")?.bool(forKey: "StandardHideDesktopIcons") == true
            || UserDefaults(suiteName: "com.apple.finder")?.object(forKey: "CreateDesktop") as? Bool == false
        guard !hidden else { return false }
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        guard NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == "com.apple.finder" else { return false }
        var window: AnyObject?
        return AXUIElementCopyAttributeValue(element, kAXWindowAttribute as CFString, &window) != .success || window == nil
    }

    private func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: AnyObject?
        AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        return value as? String
    }

    private func parent(_ element: AXUIElement) -> AXUIElement? {
        var value: AnyObject?
        guard AXUIElementCopyAttributeValue(element, kAXParentAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private func frame(_ element: AXUIElement) -> CGRect? {
        var position: AnyObject?
        var size: AnyObject?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &position) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &size) == .success,
              let position, let size else { return nil }
        var origin = CGPoint.zero
        var extent = CGSize.zero
        AXValueGetValue(position as! AXValue, .cgPoint, &origin)
        AXValueGetValue(size as! AXValue, .cgSize, &extent)
        guard extent.width > 0, extent.height > 0 else { return nil }
        return CGRect(origin: origin, size: extent)
    }
}

/// How the drop gets from one element to the next.
nonisolated enum DropMotion: String, CaseIterable, Identifiable, Sendable {
    case fade, slide
    var id: String { rawValue }
    var title: String {
        switch self {
        case .fade: "Fundido suave"
        case .slide: "Deslizar"
        }
    }

    static var current: DropMotion {
        UserDefaults.standard.string(forKey: AppSetting.dropMotion).flatMap(DropMotion.init) ?? .fade
    }
}

/// The drop on one screen. It appears and melts in place; between elements it
/// cross-fades (each element gets its own drop) or slides (one drop stretches across).
struct DropletView: View {
    let screen: CGRect

    var body: some View {
        let drop = Droplet.shared
        ZStack(alignment: .topLeading) {
            if let target = drop.target, screen.intersects(target) {
                let local = target.offsetBy(dx: -screen.minX, dy: -screen.minY).insetBy(dx: -6, dy: -2)
                let shape = RoundedRectangle(cornerRadius: min(local.height / 2, 18))
                Color.clear
                    .glassEffect(.clear, in: shape)
                    .opacity(0.45)
                    .overlay { shape.strokeBorder(.white.opacity(0.8), lineWidth: 1) }
                    .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
                    .frame(width: local.width, height: local.height)
                    .scaleEffect(drop.visible ? 1 : 0.92)
                    .opacity(drop.visible ? 1 : 0)
                    .offset(x: local.minX, y: local.minY) // grid: ok follows the element under the cursor
                    .id(DropMotion.current == .fade ? drop.generation : 0)
                    .transition(.opacity.combined(with: .scale(scale: 0.94)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
