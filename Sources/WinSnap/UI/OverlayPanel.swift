import AppKit

/// Borderless floating panel used for every piece of WinSnap UI (snap preview,
/// layouts flyout, snap bar, Snap Assist).
///
/// It is a *non-activating* panel: clicking it does not steal focus from the
/// app the user is working in, just like the Windows 11 flyouts.
final class OverlayPanel: NSPanel {

    /// Whether the panel may become key (receive keyboard events).
    /// Only the keyboard-driven flyout and Snap Assist need it.
    var acceptsKeyboard = false

    /// - Parameter interactive: `false` makes the panel transparent to the mouse
    ///   (for the snap preview); `true` lets it receive clicks and hovers.
    init(interactive: Bool, level: NSWindow.Level) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        self.level = level
        isFloatingPanel = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = interactive
        ignoresMouseEvents = !interactive
        animationBehavior = .none
        // Visible on every Space, including above full-screen apps, and never in ⌘` cycling.
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
    }

    override var canBecomeKey: Bool { acceptsKeyboard }
    override var canBecomeMain: Bool { false }
}

extension NSWindow.Level {
    /// Above menus, so the flyout wins over the native macOS green-button menu.
    static let winSnapFlyout = NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue + 1)
}

/// Factory for the translucent "acrylic" background used by Windows 11 flyouts.
enum Acrylic {

    /// A blurred, rounded background view.
    static func makeBackground(material: NSVisualEffectView.Material, cornerRadius: CGFloat) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = .behindWindow
        view.state = .active
        // A mask image (rather than layer.cornerRadius) also clips the blur itself.
        view.maskImage = roundedMask(cornerRadius: cornerRadius)
        return view
    }

    /// Stretchable rounded-rectangle mask: only the corners are drawn, the
    /// middle stretches, so one tiny image fits any size.
    static func roundedMask(cornerRadius radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}
