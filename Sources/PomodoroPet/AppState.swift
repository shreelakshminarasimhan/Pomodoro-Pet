import Foundation
import Combine

enum Phase: String {
    case working, bonus, locked, paused
}

/// The single source of truth for the whole app. Every window (pet, lock,
/// settings) just observes this and renders whatever it says — none of them
/// keep their own clock, exactly like main.js's broadcastState() pattern.
final class AppState: ObservableObject {
    @Published private(set) var phase: Phase = .working
    @Published private(set) var remainingSeconds: Int
    @Published private(set) var currentTask: String = ""
    @Published private(set) var taskDone: Bool = false
    @Published private(set) var bypassesUsed: Int = 0
    @Published private(set) var pausedUntil: Date? = nil

    private(set) var config: AppConfig

    private var pendingBreakSeconds: Int?
    private var prePausePhase: Phase = .working
    private var prePauseRemaining: Int = 0
    private var timer: Timer?

    init() {
        let loaded = AppConfig.load()
        config = loaded
        remainingSeconds = loaded.workMinutes * 60
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    private func tick() {
        switch phase {
        case .working, .bonus:
            remainingSeconds -= 1
            if remainingSeconds <= 0 {
                enterLocked(carryOverSeconds: phase == .bonus ? pendingBreakSeconds : nil)
            }
        case .locked:
            if remainingSeconds > 0 {
                remainingSeconds -= 1
            }
            if remainingSeconds <= 0 {
                remainingSeconds = 0
                let canUnlock = !config.requireTaskComplete || taskDone
                if canUnlock {
                    exitLockedToWorking()
                }
                // else: stays locked at 0:00 until markTaskDone() is called
            }
        case .paused:
            if let until = pausedUntil, Date() >= until {
                resumeFromPause()
            }
        }
    }

    // MARK: - Phase transitions

    private func enterLocked(carryOverSeconds: Int?) {
        phase = .locked
        remainingSeconds = carryOverSeconds ?? config.breakMinutes * 60
        pendingBreakSeconds = nil
        if carryOverSeconds == nil {
            currentTask = config.tasks.randomElement() ?? "Stand up, look away from the screen, and stretch."
            taskDone = false
            bypassesUsed = 0
        }
    }

    private func exitLockedToWorking() {
        phase = .working
        remainingSeconds = config.workMinutes * 60
        currentTask = ""
        taskDone = false
        bypassesUsed = 0
    }

    func pauseNow(minutes: Int?) {
        guard phase != .locked else { return } // can't skip an active lock via pause
        prePausePhase = phase
        prePauseRemaining = remainingSeconds
        phase = .paused
        pausedUntil = minutes.map { Date().addingTimeInterval(Double($0 * 60)) }
    }

    func resumeFromPause() {
        guard phase == .paused else { return }
        phase = prePausePhase
        remainingSeconds = prePauseRemaining
        pausedUntil = nil
    }

    func useBypass() {
        guard phase == .locked, bypassesUsed < config.maxBypassesPerCycle else { return }
        bypassesUsed += 1
        pendingBreakSeconds = remainingSeconds // remember how much break we still owe
        phase = .bonus
        remainingSeconds = config.bypassBonusMinutes * 60
    }

    func markTaskDone() {
        taskDone = true
        if phase == .locked && remainingSeconds <= 0 {
            exitLockedToWorking()
        }
    }

    // MARK: - Config

    func saveConfig(_ newConfig: AppConfig) {
        config = newConfig
        config.save()
        if phase == .working {
            remainingSeconds = min(remainingSeconds, config.workMinutes * 60)
        }
    }

    func updatePetPosition(_ point: StoredPoint) {
        config.petPosition = point
        config.save()
    }
}
