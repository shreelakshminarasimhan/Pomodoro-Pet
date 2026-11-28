import AppKit
import Combine

final class SettingsWindowController: NSWindowController {
    private let state: AppState
    private var cancellables = Set<AnyCancellable>()

    private let statusLabel = NSTextField(labelWithString: "")
    private let workField = NSTextField()
    private let breakField = NSTextField()
    private let holdSecondsField = NSTextField()
    private let bonusMinutesField = NSTextField()
    private let maxBypassesField = NSTextField()
    private let requireTaskCheckbox = NSButton(checkboxWithTitle: "Require the task to be marked done before unlocking", target: nil, action: nil)
    private let taskListStack = NSStackView()
    private let newTaskField = NSTextField()
    private let savedNote = NSTextField(labelWithString: "Saved")
    private var draftTasks: [String] = []

    init(state: AppState) {
        self.state = state
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 680),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Pomodoro Pet Settings"
        window.center()
        super.init(window: window)
        buildUI()
        loadFromConfig()

        state.$phase.combineLatest(state.$remainingSeconds)
            .sink { [weak self] phase, remaining in
                self?.renderStatus(phase: phase, remaining: remaining)
            }
            .store(in: &cancellables)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not used") }

    // MARK: - UI construction

    private func buildUI() {
        guard let window = window else { return }

        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        window.contentView = scrollView

        let mainStack = NSStackView()
        mainStack.orientation = .vertical
        mainStack.alignment = .leading
        mainStack.spacing = 14
        mainStack.edgeInsets = NSEdgeInsets(top: 20, left: 24, bottom: 20, right: 24)
        mainStack.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.font = .systemFont(ofSize: 12)
        statusLabel.textColor = .secondaryLabelColor
        mainStack.addArrangedSubview(statusLabel)

        // Pause row
        let pauseRow = NSStackView()
        pauseRow.orientation = .horizontal
        pauseRow.spacing = 8
        for (title, minutes) in [("Pause 30 min", 30), ("Pause 1 hr", 60), ("Pause indefinitely", -1)] {
            let button = NSButton(title: title, target: self, action: #selector(pauseTapped(_:)))
            button.tag = minutes
            button.bezelStyle = .rounded
            pauseRow.addArrangedSubview(button)
        }
        let resumeButton = NSButton(title: "Resume now", target: self, action: #selector(resumeTapped))
        resumeButton.bezelStyle = .rounded
        pauseRow.addArrangedSubview(resumeButton)
        mainStack.addArrangedSubview(pauseRow)

        mainStack.addArrangedSubview(sectionHeader("Timing"))
        mainStack.addArrangedSubview(numberRow("Work session length (minutes)", field: workField))
        mainStack.addArrangedSubview(numberRow("Break length (minutes)", field: breakField))

        mainStack.addArrangedSubview(sectionHeader("Snooze"))
        mainStack.addArrangedSubview(numberRow("Hold-to-snooze duration (seconds)", field: holdSecondsField))
        mainStack.addArrangedSubview(numberRow("Snooze grants (minutes)", field: bonusMinutesField))
        mainStack.addArrangedSubview(numberRow("Snoozes allowed per break", field: maxBypassesField))

        mainStack.addArrangedSubview(sectionHeader("Break task"))
        mainStack.addArrangedSubview(requireTaskCheckbox)

        taskListStack.orientation = .vertical
        taskListStack.alignment = .leading
        taskListStack.spacing = 6
        mainStack.addArrangedSubview(taskListStack)

        let addRow = NSStackView()
        addRow.orientation = .horizontal
        addRow.spacing = 8
        newTaskField.placeholderString = "Add a task, e.g. 10 pushups"
        newTaskField.widthAnchor.constraint(equalToConstant: 280).isActive = true
        let addButton = NSButton(title: "Add", target: self, action: #selector(addTaskTapped))
        addButton.bezelStyle = .rounded
        addRow.addArrangedSubview(newTaskField)
        addRow.addArrangedSubview(addButton)
        mainStack.addArrangedSubview(addRow)

        let saveRow = NSStackView()
        saveRow.orientation = .horizontal
        saveRow.spacing = 12
        let saveButton = NSButton(title: "Save", target: self, action: #selector(saveTapped))
        saveButton.bezelStyle = .rounded
        saveButton.keyEquivalent = "\r"
        savedNote.textColor = NSColor(red: 0.44, green: 0.62, blue: 0.51, alpha: 1)
        savedNote.isHidden = true
        saveRow.addArrangedSubview(saveButton)
        saveRow.addArrangedSubview(savedNote)
        mainStack.addArrangedSubview(saveRow)

        scrollView.documentView = mainStack
        NSLayoutConstraint.activate([
            mainStack.leadingAnchor.constraint(equalTo: scrollView.contentView.leadingAnchor),
            mainStack.trailingAnchor.constraint(equalTo: scrollView.contentView.trailingAnchor),
            mainStack.topAnchor.constraint(equalTo: scrollView.contentView.topAnchor)
        ])
    }

    private func sectionHeader(_ title: String) -> NSTextField {
        let label = NSTextField(labelWithString: title.uppercased())
        label.font = .systemFont(ofSize: 11, weight: .semibold)
        label.textColor = .secondaryLabelColor
        return label
    }

    private func numberRow(_ title: String, field: NSTextField) -> NSStackView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 8
        let label = NSTextField(labelWithString: title)
        field.widthAnchor.constraint(equalToConstant: 60).isActive = true
        field.alignment = .right
        row.addArrangedSubview(label)
        row.addArrangedSubview(field)
        return row
    }

    private func taskRow(_ text: String, index: Int) -> NSStackView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 8
        let label = NSTextField(labelWithString: text)
        label.lineBreakMode = .byWordWrapping
        label.maximumNumberOfLines = 2
        label.widthAnchor.constraint(equalToConstant: 340).isActive = true
        let removeButton = NSButton(title: "✕", target: self, action: #selector(removeTaskTapped(_:)))
        removeButton.tag = index
        removeButton.bezelStyle = .inline
        row.addArrangedSubview(label)
        row.addArrangedSubview(removeButton)
        return row
    }

    // MARK: - Data

    private func loadFromConfig() {
        let config = state.config
        workField.stringValue = String(config.workMinutes)
        breakField.stringValue = String(config.breakMinutes)
        holdSecondsField.stringValue = String(config.bypassHoldSeconds)
        bonusMinutesField.stringValue = String(config.bypassBonusMinutes)
        maxBypassesField.stringValue = String(config.maxBypassesPerCycle)
        requireTaskCheckbox.state = config.requireTaskComplete ? .on : .off
        draftTasks = config.tasks
        rebuildTaskRows()
    }

    private func rebuildTaskRows() {
        taskListStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (index, task) in draftTasks.enumerated() {
            taskListStack.addArrangedSubview(taskRow(task, index: index))
        }
    }

    private func renderStatus(phase: Phase, remaining: Int) {
        let clock = PetView.formatClock(remaining)
        switch phase {
        case .working: statusLabel.stringValue = "Working — next break in \(clock)"
        case .bonus: statusLabel.stringValue = "Snoozed — break resumes in \(clock)"
        case .locked: statusLabel.stringValue = "On a break — \(clock) left"
        case .paused: statusLabel.stringValue = "Paused for a meeting"
        }
    }

    // MARK: - Actions

    @objc private func pauseTapped(_ sender: NSButton) {
        state.pauseNow(minutes: sender.tag == -1 ? nil : sender.tag)
    }

    @objc private func resumeTapped() {
        state.resumeFromPause()
    }

    @objc private func addTaskTapped() {
        let text = newTaskField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        draftTasks.append(text)
        newTaskField.stringValue = ""
        rebuildTaskRows()
    }

    @objc private func removeTaskTapped(_ sender: NSButton) {
        guard draftTasks.indices.contains(sender.tag) else { return }
        draftTasks.remove(at: sender.tag)
        rebuildTaskRows()
    }

    @objc private func saveTapped() {
        var config = state.config
        config.workMinutes = max(5, Int(workField.stringValue) ?? 30)
        config.breakMinutes = max(1, Int(breakField.stringValue) ?? 5)
        config.bypassHoldSeconds = max(2, Int(holdSecondsField.stringValue) ?? 5)
        config.bypassBonusMinutes = max(1, Int(bonusMinutesField.stringValue) ?? 5)
        config.maxBypassesPerCycle = max(0, Int(maxBypassesField.stringValue) ?? 1)
        config.requireTaskComplete = requireTaskCheckbox.state == .on
        config.tasks = draftTasks.isEmpty ? ["Stand up and stretch"] : draftTasks
        state.saveConfig(config)

        savedNote.isHidden = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.savedNote.isHidden = true
        }
    }
}
