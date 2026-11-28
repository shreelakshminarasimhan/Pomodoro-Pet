import AppKit
import Combine

final class StatusBarController {
    private let state: AppState
    private let statusItem: NSStatusItem
    private var cancellables = Set<AnyCancellable>()

    var onOpenSettings: (() -> Void)?
    var onShowPet: (() -> Void)?
    var onQuitRequested: (() -> Void)?

    init(state: AppState) {
        self.state = state
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(
            systemSymbolName: "pawprint.fill",
            accessibilityDescription: "Pomodoro Pet"
        )

        state.$phase.combineLatest(state.$remainingSeconds, state.$pausedUntil)
            .sink { [weak self] _ in self?.rebuildMenu() }
            .store(in: &cancellables)

        rebuildMenu()
    }

    private func statusLabel() -> String {
        let clock = PetView.formatClock(state.remainingSeconds)
        switch state.phase {
        case .working: return "Next break in \(clock)"
        case .bonus: return "Snoozed — break in \(clock)"
        case .locked: return "On a break — \(clock) left"
        case .paused:
            if let until = state.pausedUntil {
                let formatter = DateFormatter()
                formatter.timeStyle = .short
                return "Paused until \(formatter.string(from: until))"
            }
            return "Paused (meeting mode)"
        }
    }

    private func rebuildMenu() {
        let label = statusLabel()
        statusItem.button?.toolTip = label

        let menu = NSMenu()
        let statusMenuItem = NSMenuItem(title: label, action: nil, keyEquivalent: "")
        statusMenuItem.isEnabled = false
        menu.addItem(statusMenuItem)
        menu.addItem(.separator())

        let isPaused = state.phase == .paused
        let canPause = !isPaused && state.phase != .locked

        let pauseMenu = NSMenu()
        for (title, minutes) in [("30 minutes", 30), ("1 hour", 60), ("2 hours", 120), ("Until I resume it", -1)] {
            let item = NSMenuItem(title: title, action: #selector(pauseSelected(_:)), keyEquivalent: "")
            item.tag = minutes
            item.target = self
            pauseMenu.addItem(item)
        }
        let pauseItem = NSMenuItem(title: "Pause for meeting", action: nil, keyEquivalent: "")
        pauseItem.submenu = pauseMenu
        pauseItem.isEnabled = canPause
        menu.addItem(pauseItem)

        let resumeItem = NSMenuItem(title: "Resume now", action: #selector(resumeSelected), keyEquivalent: "")
        resumeItem.target = self
        resumeItem.isEnabled = isPaused
        menu.addItem(resumeItem)
        menu.addItem(.separator())

        let showPetItem = NSMenuItem(title: "Show pet", action: #selector(showPetSelected), keyEquivalent: "")
        showPetItem.target = self
        menu.addItem(showPetItem)

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(settingsSelected), keyEquivalent: "")
        settingsItem.target = self
        menu.addItem(settingsItem)
        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit", action: #selector(quitSelected), keyEquivalent: "")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    @objc private func pauseSelected(_ sender: NSMenuItem) {
        state.pauseNow(minutes: sender.tag == -1 ? nil : sender.tag)
    }

    @objc private func resumeSelected() {
        state.resumeFromPause()
    }

    @objc private func showPetSelected() {
        onShowPet?()
    }

    @objc private func settingsSelected() {
        onOpenSettings?()
    }

    @objc private func quitSelected() {
        onQuitRequested?()
    }
}
