import AppKit
import Combine

final class PetWindowController: NSWindowController, NSWindowDelegate {
    private let state: AppState
    private let petView: PetView
    private var cancellables = Set<AnyCancellable>()
    private var savePositionWorkItem: DispatchWorkItem?

    var onOpenSettings: (() -> Void)?
    var onContextMenuRequest: ((NSPoint) -> Void)?

    init(state: AppState) {
        self.state = state
        let size = NSSize(width: 148, height: 148)

        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        var origin = NSPoint(
            x: screenFrame.maxX - size.width - 24,
            y: screenFrame.minY + 24
        )
        if let saved = state.config.petPosition {
            origin = NSPoint(x: saved.x, y: saved.y)
        }

        let window = NSWindow(
            contentRect: NSRect(origin: origin, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .normal // ordinary window — other apps cover it naturally
        window.isMovableByWindowBackground = true
        window.ignoresMouseEvents = false

        petView = PetView(frame: NSRect(origin: .zero, size: size))
        window.contentView = petView

        super.init(window: window)
        window.delegate = self
        petView.controller = self

        state.$phase.combineLatest(state.$remainingSeconds, state.$pausedUntil, state.$bypassesUsed)
            .sink { [weak self] _ in self?.render() }
            .store(in: &cancellables)

        render()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not used") }

    private func render() {
        petView.update(
            phase: state.phase,
            remainingSeconds: state.remainingSeconds,
            workMinutes: state.config.workMinutes,
            breakMinutes: state.config.breakMinutes,
            bonusMinutes: state.config.bypassBonusMinutes
        )
    }

    // MARK: - Position persistence

    func windowDidMove(_ notification: Notification) {
        guard let frame = window?.frame else { return }
        savePositionWorkItem?.cancel()
        let point = StoredPoint(x: frame.origin.x, y: frame.origin.y)
        let work = DispatchWorkItem { [weak self] in
            self?.state.updatePetPosition(point)
        }
        savePositionWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }
}

/// The little creature: a progress ring (CAShapeLayer) plus a hand-drawn
/// body/ears/eyes, redrawn whenever the state changes.
final class PetView: NSView {
    weak var controller: PetWindowController?

    private let ringLayer = CAShapeLayer()
    private let ringTrackLayer = CAShapeLayer()
    private let petImage: NSImage? = Assets.image(named: "pet")
    private var moodColor: NSColor = PetView.calmColor
    private var isPaused = false

    static let calmColor = NSColor(red: 0.56, green: 0.72, blue: 0.61, alpha: 1)
    static let urgentColor = NSColor(red: 0.88, green: 0.64, blue: 0.35, alpha: 1)
    static let borrowedColor = NSColor(red: 0.88, green: 0.54, blue: 0.42, alpha: 1)
    static let lockedColor = NSColor(red: 0.77, green: 0.53, blue: 0.23, alpha: 1)
    static let pausedColor = NSColor(red: 0.54, green: 0.58, blue: 0.63, alpha: 1)

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = .clear

        let center = NSPoint(x: frameRect.width / 2, y: frameRect.height / 2)
        let radius: CGFloat = 64
        let ringPath = CGPath(
            ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2),
            transform: nil
        )

        ringTrackLayer.path = ringPath
        ringTrackLayer.fillColor = NSColor.clear.cgColor
        ringTrackLayer.strokeColor = NSColor.white.withAlphaComponent(0.22).cgColor
        ringTrackLayer.lineWidth = 5
        layer?.addSublayer(ringTrackLayer)

        ringLayer.path = ringPath
        ringLayer.fillColor = NSColor.clear.cgColor
        ringLayer.strokeColor = PetView.calmColor.cgColor
        ringLayer.lineWidth = 5
        ringLayer.lineCap = .round
        ringLayer.strokeStart = 0
        ringLayer.strokeEnd = 1
        // Start the ring at 12 o'clock and go clockwise, like the CSS version.
        ringLayer.transform = CATransform3DMakeRotation(-.pi / 2, 0, 0, 1)
        layer?.addSublayer(ringLayer)

    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not used") }

    func update(phase: Phase, remainingSeconds: Int, workMinutes: Int, breakMinutes: Int, bonusMinutes: Int) {
        let totalSeconds: Int
        switch phase {
        case .working:
            totalSeconds = workMinutes * 60
            moodColor = remainingSeconds <= 300 ? PetView.urgentColor : PetView.calmColor
        case .bonus:
            totalSeconds = bonusMinutes * 60
            moodColor = PetView.borrowedColor
        case .locked:
            totalSeconds = breakMinutes * 60
            moodColor = PetView.lockedColor
        case .paused:
            totalSeconds = 1
            moodColor = PetView.pausedColor
        }

        let fraction: CGFloat = phase == .paused
            ? 1
            : max(0, min(1, CGFloat(remainingSeconds) / CGFloat(max(totalSeconds, 1))))

        CATransaction.begin()
        CATransaction.setAnimationDuration(0.5)
        ringLayer.strokeEnd = fraction
        ringLayer.strokeColor = moodColor.cgColor
        CATransaction.commit()

        self.isPaused = (phase == .paused)
        self.remainingSeconds = remainingSeconds
        self.phaseLabel = phase == .paused ? "Paused" : Self.formatClock(remainingSeconds)
        needsDisplay = true
    }

    private var remainingSeconds: Int = 1800
    private var phaseLabel: String = "30:00"

    static func formatClock(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        if let image = petImage {
            drawPetImage(image)
        } else {
            drawFallbackCreature()
        }

        // Clock pill
        let text = phaseLabel as NSString
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: NSColor.white
        ]
        let textSize = text.size(withAttributes: attrs)
        let pillWidth = textSize.width + 20
        let pillRect = NSRect(x: (bounds.width - pillWidth) / 2, y: 8, width: pillWidth, height: 20)
        let pillPath = NSBezierPath(roundedRect: pillRect, xRadius: 10, yRadius: 10)
        NSColor.black.withAlphaComponent(0.55).setFill()
        pillPath.fill()
        text.draw(
            at: NSPoint(x: pillRect.midX - textSize.width / 2, y: pillRect.midY - textSize.height / 2 + 1),
            withAttributes: attrs
        )
    }

    /// Draws your pet.png, scaled to fit and centred inside the ring.
    private func drawPetImage(_ image: NSImage) {
        let maxSide = Appearance.petImageSize
        let imageSize = image.size
        guard imageSize.width > 0, imageSize.height > 0 else { return }
        let scale = min(maxSide / imageSize.width, maxSide / imageSize.height)
        let w = imageSize.width * scale
        let h = imageSize.height * scale
        let rect = NSRect(x: (bounds.width - w) / 2, y: 32 + (maxSide - h) / 2, width: w, height: h)
        image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: isPaused ? 0.5 : 1.0)
    }

    /// The built-in drawn pet, used when there's no pet.png.
    private func drawFallbackCreature() {
        // Body
        let bodyRect = NSRect(x: 34, y: 50, width: 80, height: 68)
        let bodyPath = NSBezierPath(roundedRect: bodyRect, xRadius: 34, yRadius: 32)
        moodColor.setFill()
        bodyPath.fill()

        // Ears
        NSBezierPath(ovalIn: NSRect(x: 44, y: 108, width: 20, height: 20)).fill()
        NSBezierPath(ovalIn: NSRect(x: 84, y: 108, width: 20, height: 20)).fill()

        // Eyes
        let ink = NSColor(red: 0.07, green: 0.09, blue: 0.12, alpha: 1)
        ink.setFill()
        NSBezierPath(ovalIn: NSRect(x: 57, y: 88, width: 8, height: 8)).fill()
        NSBezierPath(ovalIn: NSRect(x: 83, y: 88, width: 8, height: 8)).fill()

        // Mouth
        let mouthPath = NSBezierPath()
        mouthPath.move(to: NSPoint(x: 67, y: 80))
        mouthPath.curve(
            to: NSPoint(x: 81, y: 80),
            controlPoint1: NSPoint(x: 70, y: 74),
            controlPoint2: NSPoint(x: 78, y: 74)
        )
        mouthPath.lineWidth = 2
        ink.setStroke()
        mouthPath.stroke()
    }

    // MARK: - Interaction

    override func mouseUp(with event: NSEvent) {
        if event.clickCount == 2 {
            controller?.onOpenSettings?()
        }
        super.mouseUp(with: event)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        controller?.onContextMenuRequest?(event.locationInWindow)
        return buildContextMenu()
    }

    private func buildContextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: "")
        menu.items.last?.target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit", action: #selector(quitApp), keyEquivalent: "")
        menu.items.last?.target = self
        return menu
    }

    @objc private func openSettings() {
        controller?.onOpenSettings?()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
