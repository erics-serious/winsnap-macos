import AppKit

/// The translucent rectangle showing where a dragged window will land
/// (the "snap preview" of Windows 11).
final class SnapPreviewWindow {

    // Normal level so that the preview can sit *below* the dragged window, like on Windows.
    private let panel = OverlayPanel(interactive: false, level: .normal)

    /// Current target frame in AX space (`nil` when hidden).
    private var currentFrame: CGRect?

    /// Incremented on every show/hide so that a finished fade-out cannot hide a
    /// preview that was shown again in the meantime.
    private var generation = 0

    /// Visual inset so the preview looks like a card floating inside the zone.
    private let inset: CGFloat = 6

    init() {
        // Subviews must start with the container's size for autoresizing to work.
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 100, height: 100))

        let blur = Acrylic.makeBackground(material: .hudWindow, cornerRadius: 12)
        blur.frame = container.bounds
        blur.autoresizingMask = [.width, .height]
        container.addSubview(blur)

        // Accent-colored tint + light border, drawn by Core Animation (cheap).
        let tint = NSView(frame: container.bounds)
        tint.wantsLayer = true
        tint.layer?.cornerRadius = 12
        tint.layer?.borderWidth = 1
        tint.autoresizingMask = [.width, .height]
        container.addSubview(tint)
        tintView = tint

        panel.contentView = container
    }

    private weak var tintView: NSView?

    /// Shows (or moves) the preview to `frame` (AX space). Cheap to call on every
    /// mouse event: nothing happens if the frame did not change.
    /// - Parameter windowNumber: window-server number of the dragged window; the
    ///   preview is placed right below it (and above every other window).
    func show(frame: CGRect, below windowNumber: Int?) {
        guard frame != currentFrame else { return }
        let wasVisible = currentFrame != nil
        currentFrame = frame
        generation += 1

        let target = ScreenGeometry.cocoaRect(fromAX: frame).insetBy(dx: inset, dy: inset)
        updateColors()

        if wasVisible {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.12
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(target, display: true)
                panel.animator().alphaValue = 1
            }
        } else {
            // Grow from a slightly smaller rectangle, like the Windows animation.
            panel.setFrame(target.insetBy(dx: target.width * 0.04, dy: target.height * 0.04), display: false)
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            if let windowNumber {
                panel.order(.below, relativeTo: windowNumber)
            }
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.15
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(target, display: true)
                panel.animator().alphaValue = 1
            }
        }
    }

    func hide() {
        guard currentFrame != nil else { return }
        currentFrame = nil
        generation += 1
        let hideGeneration = generation

        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.1
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            guard let self, self.generation == hideGeneration else { return }
            self.panel.orderOut(nil)
        })
    }

    /// Follows the system accent color and light / dark mode.
    private func updateColors() {
        guard let layer = tintView?.layer else { return }
        panel.contentView?.effectiveAppearance.performAsCurrentDrawingAppearance {
            layer.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.18).cgColor
            layer.borderColor = NSColor.white.withAlphaComponent(0.55).cgColor
        }
    }
}
