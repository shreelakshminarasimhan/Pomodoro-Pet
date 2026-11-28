import AppKit
import Combine

final class LockWindowController: NSWindowController, NSWindowDelegate {
    private let state: AppState
    private let lockView: LockView
    private var cancellables = Set<AnyCancellable>()

    init(state: AppState) {
        self.state = state
        let screenFrame = NSScreen.main?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        let window = NSWindow(
            contentRect: screenFrame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = true
        window.backgroundColor = NSColor(red: 0.05, green: 0.07, blue: 0.09, alpha: 1)
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        window.isMovable = false
        window.hidesOnDeactivate = false

        lockView = LockView(frame: NSRect(origin: .zero, size: screenFrame.size))
        window.contentView = lockView

        super.init(window: window)
        window.delegate = self
        lockView.onDone = { [weak state] in state?.markTaskDone() }
        lockView.onBypassComplete = { [weak state] in state?.useBypass() }

        state.$phase.combineLatest(state.$remainingSeconds, state.$taskDone, state.$bypassesUsed)
            .sink { [weak self] _ in self?.render() }
            .store(in: &cancellables)

        render()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not used") }

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(sender)
    }

    private func render() {
        lockView.update(
            remainingSeconds: state.remainingSeconds,
            task: state.currentTask,
            taskDone: state.taskDone,
            requireTaskComplete: state.config.requireTaskComplete,
            bypassesUsed: state.bypassesUsed,
            maxBypasses: state.config.maxBypassesPerCycle,
            bypassHoldSeconds: state.config.bypassHoldSeconds,
            bypassBonusMinutes: state.config.bypassBonusMinutes
        )
    }

    // Gently pull focus back if the person alt-tabs away mid-lock.
    func windowDidResignKey(_ notification: Notification) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self, self.state.phase == .locked else { return }
            NSApp.activate(ignoringOtherApps: true)
            self.window?.makeKeyAndOrderFront(nil)
        }
    }
}

final class LockView: NSView {
    var onDone: (() -> Void)?
    var onBypassComplete: (() -> Void)?

    private let eyebrow = LockView.makeLabel(size: 15, weight: .regular, color: LockView.muted)
    private let countdown = LockView.makeLabel(size: 92, weight: .light, color: LockView.ink)
    private let taskCardBG = NSView()
    private let taskLabelSmall = LockView.makeLabel(size: 12, weight: .semibold, color: LockView.muted)
    private let taskText = LockView.makeLabel(size: 22, weight: .medium, color: LockView.ink)
    private let doneButton = NSButton()
    private let doneConfirm = LockView.makeLabel(size: 13, weight: .regular, color: LockView.sage)
    private let waitingNote = LockView.makeLabel(size: 14, weight: .regular, color: LockView.amber)
    private let bypassHint = LockView.makeLabel(size: 12, weight: .regular, color: LockView.muted)
    private let bypassUsedNote = LockView.makeLabel(size: 12, weight: .regular, color: LockView.muted)
    private let snoozeButton = HoldToConfirmButton()

    static let ink = NSColor(red: 0.93, green: 0.92, blue: 0.89, alpha: 1)
    static let muted = NSColor(red: 0.54, green: 0.58, blue: 0.63, alpha: 1)
    static let sage = NSColor(red: 0.56, green: 0.72, blue: 0.61, alpha: 1)
    static let amber = NSColor(red: 0.88, green: 0.64, blue: 0.35, alpha: 1)

    private let containerSize = NSSize(width: 560, height: 400)

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor(red: 0.05, green: 0.07, blue: 0.09, alpha: 1).cgColor

        // Bottom-most layer: your background image (or the fallback gradient).
        let background = LockBackgroundView(frame: bounds)
        background.autoresizingMask = [.width, .height]
        addSubview(background)

        let container = NSView(frame: NSRect(origin: .zero, size: containerSize))
        container.translatesAutoresizingMaskIntoConstraints = true
        addSubview(container)

        eyebrow.stringValue = "BREAK TIME"
        eyebrow.frame = NSRect(x: 0, y: 374, width: 560, height: 20)
        eyebrow.alignment = .center

        countdown.stringValue = "5:00"
        countdown.frame = NSRect(x: 0, y: 268, width: 560, height: 100)
        countdown.alignment = .center

        taskCardBG.wantsLayer = true
        taskCardBG.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.04).cgColor
        taskCardBG.layer?.borderColor = NSColor.white.withAlphaComponent(0.08).cgColor
        taskCardBG.layer?.borderWidth = 1
        taskCardBG.layer?.cornerRadius = 18
        taskCardBG.frame = NSRect(x: 0, y: 30, width: 560, height: 210)

        taskLabelSmall.stringValue = "BEFORE YOU SIT BACK DOWN"
        taskLabelSmall.frame = NSRect(x: 32, y: 192, width: 496, height: 16)
        taskLabelSmall.alignment = .center

        taskText.stringValue = "Stretch your neck"
        taskText.frame = NSRect(x: 32, y: 130, width: 496, height: 52)
        taskText.alignment = .center
        taskText.maximumNumberOfLines = 2
        taskText.lineBreakMode = .byWordWrapping
        taskText.cell?.wraps = true

        doneButton.title = "  Done"
        doneButton.bezelStyle = .rounded
        doneButton.frame = NSRect(x: 230, y: 78, width: 100, height: 32)
        doneButton.target = self
        doneButton.action = #selector(doneTapped)

        doneConfirm.stringValue = "Nice. The lock lifts when the clock hits zero."
        doneConfirm.frame = NSRect(x: 32, y: 44, width: 496, height: 16)
        doneConfirm.alignment = .center
        doneConfirm.isHidden = true

        waitingNote.stringValue = "Mark the task done to unlock — time's already up."
        waitingNote.frame = NSRect(x: 0, y: 0, width: 560, height: 18)
        waitingNote.alignment = .center
        waitingNote.isHidden = true

        // These two sit just below the card; container height accounts for them.
        bypassHint.stringValue = "In the middle of something urgent?"
        bypassHint.alignment = .center

        bypassUsedNote.stringValue = "You've used your snooze for this break."
        bypassUsedNote.alignment = .center
        bypassUsedNote.isHidden = true

        snoozeButton.onComplete = { [weak self] in self?.onBypassComplete?() }

        [eyebrow, countdown, taskCardBG].forEach { container.addSubview($0) }
        [taskLabelSmall, taskText, doneButton, doneConfirm].forEach { taskCardBG.addSubview($0) }
        container.addSubview(waitingNote)

        // Bypass zone lives below the main container, in its own coordinate strip.
        addSubview(bypassHint)
        addSubview(snoozeButton)
        addSubview(bypassUsedNote)

        self.mainContainer = container
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not used") }

    private var mainContainer: NSView!

    override func layout() {
        super.layout()
        let cx = (bounds.width - containerSize.width) / 2
        let cy = (bounds.height - containerSize.height) / 2 + 40
        mainContainer.frame = NSRect(x: cx, y: cy, width: containerSize.width, height: containerSize.height)

        bypassHint.frame = NSRect(x: cx, y: cy - 34, width: containerSize.width, height: 16)
        snoozeButton.frame = NSRect(x: cx + 150, y: cy - 100, width: 260, height: 56)
        bypassUsedNote.frame = NSRect(x: cx, y: cy - 80, width: containerSize.width, height: 16)
    }

    func update(
        remainingSeconds: Int,
        task: String,
        taskDone: Bool,
        requireTaskComplete: Bool,
        bypassesUsed: Int,
        maxBypasses: Int,
        bypassHoldSeconds: Int,
        bypassBonusMinutes: Int
    ) {
        countdown.stringValue = PetView.formatClock(remainingSeconds)
        taskText.stringValue = task.isEmpty ? "Take a breather" : task

        let waiting = remainingSeconds <= 0 && requireTaskComplete && !taskDone
        waitingNote.isHidden = !waiting

        doneConfirm.isHidden = !taskDone
        doneButton.title = taskDone ? "  ✓ Done" : "  Done"
        doneButton.isEnabled = !taskDone

        let bypassAvailable = bypassesUsed < maxBypasses
        snoozeButton.isHidden = !bypassAvailable
        bypassHint.isHidden = !bypassAvailable
        bypassUsedNote.isHidden = bypassAvailable
        snoozeButton.holdSeconds = Double(bypassHoldSeconds)
        snoozeButton.label = "Hold \(bypassHoldSeconds)s for \(bypassBonusMinutes) more minutes"
    }

    @objc private func doneTapped() {
        onDone?()
    }

    private static func makeLabel(size: CGFloat, weight: NSFont.Weight, color: NSColor) -> NSTextField {
        let label = NSTextField(labelWithString: "")
        label.font = NSFont.systemFont(ofSize: size, weight: weight)
        label.textColor = color
        label.isBezeled = false
        label.isEditable = false
        label.drawsBackground = false
        return label
    }
}

/// Paints the lock-screen background: your image scaled to fill the screen with a
/// dark veil on top for readability, or a soft gradient if there's no image.
final class LockBackgroundView: NSView {
    private let image: NSImage? = Assets.image(named: "lock-background")

    override func draw(_ dirtyRect: NSRect) {
        if let image = image, image.size.width > 0, image.size.height > 0 {
            let scale = max(bounds.width / image.size.width, bounds.height / image.size.height)
            let w = image.size.width * scale
            let h = image.size.height * scale
            let rect = NSRect(x: (bounds.width - w) / 2, y: (bounds.height - h) / 2, width: w, height: h)
            image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1.0)
            NSColor.black.withAlphaComponent(Appearance.lockOverlayOpacity).setFill()
            bounds.fill()
        } else {
            let gradient = NSGradient(colors: [Appearance.lockGradientTop, Appearance.lockGradientBottom])
            gradient?.draw(in: bounds, angle: -90)
        }
    }
}

/// A button you must press and hold for `holdSeconds` to trigger — the
/// friction is the point. Draws its own fill progress as you hold.
final class HoldToConfirmButton: NSView {
    var onComplete: (() -> Void)?
    var holdSeconds: Double = 5
    var label: String = "Hold to confirm" { didSet { needsDisplay = true } }

    private var progress: CGFloat = 0
    private var holdTimer: Timer?
    private var holdStart: Date?

    private var trackingArea: NSTrackingArea?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) not used") }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    override func draw(_ dirtyRect: NSRect) {
        let amber = NSColor(red: 0.88, green: 0.64, blue: 0.35, alpha: 1)
        let bg = NSBezierPath(roundedRect: bounds, xRadius: 14, yRadius: 14)
        amber.withAlphaComponent(0.08).setFill()
        bg.fill()
        amber.withAlphaComponent(0.35).setStroke()
        bg.lineWidth = 1
        bg.stroke()

        if progress > 0 {
            let fillRect = NSRect(x: 0, y: 0, width: bounds.width * progress, height: bounds.height)
            let clip = NSBezierPath(roundedRect: bounds, xRadius: 14, yRadius: 14)
            NSGraphicsContext.saveGraphicsState()
            clip.addClip()
            amber.withAlphaComponent(0.35).setFill()
            NSBezierPath(rect: fillRect).fill()
            NSGraphicsContext.restoreGraphicsState()
        }

        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .medium),
            .foregroundColor: amber
        ]
        let size = (label as NSString).size(withAttributes: attrs)
        (label as NSString).draw(
            at: NSPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2),
            withAttributes: attrs
        )
    }

    override func mouseDown(with event: NSEvent) {
        holdStart = Date()
        holdTimer?.invalidate()
        holdTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            self?.tickHold()
        }
    }

    override func mouseUp(with event: NSEvent) {
        cancelHold()
    }

    override func mouseExited(with event: NSEvent) {
        cancelHold()
    }

    private func tickHold() {
        guard let start = holdStart else { return }
        let elapsed = Date().timeIntervalSince(start)
        progress = CGFloat(min(1, elapsed / max(holdSeconds, 0.1)))
        needsDisplay = true
        if progress >= 1 {
            cancelHold()
            onComplete?()
        }
    }

    private func cancelHold() {
        holdTimer?.invalidate()
        holdTimer = nil
        holdStart = nil
        progress = 0
        needsDisplay = true
    }
}
