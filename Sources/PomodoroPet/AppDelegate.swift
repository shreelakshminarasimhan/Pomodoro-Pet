import AppKit
import Combine

final class AppDelegate: NSObject, NSApplicationDelegate {
    let state = AppState()

    private var petController: PetWindowController!
    private var statusBarController: StatusBarController!
    private var lockController: LockWindowController?
    private var settingsController: SettingsWindowController?
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        petController = PetWindowController(state: state)
        petController.onOpenSettings = { [weak self] in self?.openSettings() }
        petController.showWindow(nil)

        statusBarController = StatusBarController(state: state)
        statusBarController.onOpenSettings = { [weak self] in self?.openSettings() }
        statusBarController.onShowPet = { [weak self] in
            self?.petController.showWindow(nil)
            self?.petController.window?.orderFrontRegardless()
        }
        statusBarController.onQuitRequested = { [weak self] in self?.requestQuit() }

        state.$phase
            .removeDuplicates()
            .sink { [weak self] phase in
                self?.handlePhaseChange(phase)
            }
            .store(in: &cancellables)
    }

    private func handlePhaseChange(_ phase: Phase) {
        if phase == .locked {
            showLock()
        } else {
            hideLock()
        }
    }

    private func showLock() {
        guard lockController == nil else { return }
        let controller = LockWindowController(state: state)
        lockController = controller
        controller.showWindow(nil)
    }

    private func hideLock() {
        lockController?.close()
        lockController = nil
    }

    private func openSettings() {
        if settingsController == nil {
            settingsController = SettingsWindowController(state: state)
        }
        settingsController?.showWindow(nil)
        settingsController?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func requestQuit() {
        if state.phase == .locked {
            let alert = NSAlert()
            alert.messageText = "You're mid-break."
            alert.informativeText = "Quitting now skips your break. Quit anyway?"
            alert.addButton(withTitle: "Quit anyway")
            alert.addButton(withTitle: "Cancel")
            alert.alertStyle = .warning
            NSApp.activate(ignoringOtherApps: true)
            let response = alert.runModal()
            guard response == .alertFirstButtonReturn else { return }
        }
        NSApp.terminate(nil)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // Catches Cmd+Q-style requests too, in case any ever get bound.
        // Force-quits via Activity Monitor bypass this — expected and fine;
        // see the README for why that's intentional.
        if state.phase == .locked {
            let alert = NSAlert()
            alert.messageText = "You're mid-break."
            alert.informativeText = "Quitting now skips your break. Quit anyway?"
            alert.addButton(withTitle: "Quit anyway")
            alert.addButton(withTitle: "Cancel")
            alert.alertStyle = .warning
            NSApp.activate(ignoringOtherApps: true)
            let response = alert.runModal()
            return response == .alertFirstButtonReturn ? .terminateNow : .terminateCancel
        }
        return .terminateNow
    }
}
