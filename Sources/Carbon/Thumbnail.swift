import AppKit

/// The floating preview that rises into the bottom-right of a display after a capture.
/// Click opens the file, drag carries it into another app, hovering keeps it around.
final class ThumbnailPanel: NSPanel {
    private static let maxSize = NSSize(width: 220, height: 150)
    private static let minSide: CGFloat = 24
    private static let margin: CGFloat = 16
    private static let lifetime: TimeInterval = 5
    private let restingOrigin: NSPoint
    private var dismissal: DispatchWorkItem?
    private var isDragging = false
    private var isDismissing = false
    /// Called once the panel is off screen.
    var onClose: (() -> Void)?

    /// The picture scaled down to fit, and never a sliver: a very wide or tall one sits inside a panel with room
    /// to click and to show its border.
    static func size(for picture: NSSize) -> NSSize {
        let fit = min(maxSize.width / picture.width, maxSize.height / picture.height, 1)
        return NSSize(width: max(picture.width * fit, minSide).rounded(), height: max(picture.height * fit, minSide).rounded())
    }

    init(_ shot: Screenshot, on screen: NSScreen) {
        let size = Self.size(for: shot.image.size)
        let visible = screen.visibleFrame
        restingOrigin = NSPoint(x: visible.maxX - size.width - Self.margin, y: visible.minY + Self.margin)
        // Rises from slightly below instead of sliding in from the right, which would spill onto an adjacent monitor.
        let start = NSPoint(x: restingOrigin.x, y: restingOrigin.y - 12)
        super.init(contentRect: NSRect(origin: start, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isReleasedWhenClosed = false
        animationBehavior = .none

        let view = ThumbnailView(frame: NSRect(origin: .zero, size: size), shot: shot)
        view.onOpen = { [weak self] in
            NSWorkspace.shared.open(shot.url)
            self?.dismiss()
        }
        view.onHover = { [weak self] hovering in
            guard let self, !isDragging, !isDismissing else { return }
            if hovering { dismissal?.cancel() } else { scheduleDismissal(after: 1.5) }
        }
        // Stays for the whole drag. It leaves once dropped somewhere, and waits for another try if the drag was
        // cancelled: for as long as the pointer is still on it, since no new hover will come to say so.
        view.onDrag = { [weak self] began, dropped in
            guard let self else { return }
            isDragging = began
            if began { dismissal?.cancel() } else if dropped { dismiss() }
            else if !frame.contains(NSEvent.mouseLocation) { scheduleDismissal(after: 1.5) }
        }
        contentView = view
    }

    func present() {
        alphaValue = 0
        orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.28
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().alphaValue = 1
            animator().setFrame(NSRect(origin: restingOrigin, size: frame.size), display: true)
        }
        scheduleDismissal(after: Self.lifetime)
    }

    func dismiss() {
        guard !isDismissing else { return }
        isDismissing = true
        (contentView as? ThumbnailView)?.isLive = false // no click or drag while it fades
        dismissal?.cancel()
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.22
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            animator().alphaValue = 0
            animator().setFrame(frame.offsetBy(dx: 0, dy: -12), display: true)
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                self?.orderOut(nil)
                self?.onClose?()
            }
        })
    }

    /// Gone at once, with nothing left to fire later.
    override func close() {
        isDismissing = true
        dismissal?.cancel()
        super.close()
    }

    private func scheduleDismissal(after seconds: TimeInterval) {
        dismissal?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.dismiss() }
        dismissal = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }
}

private final class ThumbnailView: NSView, NSDraggingSource {
    var onOpen: (() -> Void)?
    var onHover: ((Bool) -> Void)?
    var onDrag: ((_ began: Bool, _ dropped: Bool) -> Void)?
    var isLive = true
    private let shot: Screenshot
    private var pressOrigin: NSPoint?
    private var dragged = false

    init(frame: NSRect, shot: Screenshot) {
        self.shot = shot
        super.init(frame: frame)
        wantsLayer = true
        layer?.contents = shot.image
        layer?.contentsGravity = .resizeAspect
        layer?.cornerRadius = 6
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.borderWidth = 1.5
        layer?.borderColor = NSColor.white.cgColor
    }
    required init?(coder: NSCoder) { nil }

    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        super.updateTrackingAreas()
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseEntered(with event: NSEvent) { onHover?(true) }
    override func mouseExited(with event: NSEvent) { onHover?(false) }

    override func mouseDown(with event: NSEvent) {
        pressOrigin = event.locationInWindow
        dragged = false
    }
    override func mouseUp(with event: NSEvent) {
        defer { pressOrigin = nil }
        if isLive, pressOrigin != nil, !dragged { onOpen?() }
    }
    override func mouseDragged(with event: NSEvent) {
        guard isLive, let origin = pressOrigin, !dragged,
              hypot(event.locationInWindow.x - origin.x, event.locationInWindow.y - origin.y) > 4 else { return }
        dragged = true
        let item = NSDraggingItem(pasteboardWriter: shot.url as NSURL)
        item.setDraggingFrame(bounds, contents: shot.image)
        beginDraggingSession(with: [item], event: event, source: self)
    }
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { .copy }
    func draggingSession(_ session: NSDraggingSession, willBeginAt screenPoint: NSPoint) { onDrag?(true, false) }
    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        onDrag?(false, operation != [])
    }
}
