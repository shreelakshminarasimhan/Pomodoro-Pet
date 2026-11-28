import Foundation

/// A plain, Codable point so we don't depend on CGPoint's Codable
/// conformance (which has varied across SDK versions).
struct StoredPoint: Codable, Equatable {
    var x: Double
    var y: Double
}

struct AppConfig: Codable, Equatable {
    var workMinutes: Int = 30
    var breakMinutes: Int = 5
    var bypassHoldSeconds: Int = 5
    var bypassBonusMinutes: Int = 5
    var maxBypassesPerCycle: Int = 1
    var requireTaskComplete: Bool = true
    var petPosition: StoredPoint? = nil
    var tasks: [String] = [
        "Do 10 pushups (or wall push-ups)",
        "Slow neck circles — 30 seconds each direction",
        "Roll your shoulders back, 20 reps",
        "Lie flat on your back on the floor or bed for the whole break",
        "Walk to get a glass of water and drink it",
        "Doorway chest stretch, 30 seconds each arm",
        "Wrist and finger stretches, both hands",
        "Read one page of a book — a real one, not your phone"
    ]

    private static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("PomodoroPet", isDirectory: true)
            .appendingPathComponent("config.json")
    }

    static func load() -> AppConfig {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode(AppConfig.self, from: data) else {
            return AppConfig()
        }
        return decoded
    }

    func save() {
        let url = Self.fileURL
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let data = try JSONEncoder().encode(self)
            try data.write(to: url, options: .atomic)
        } catch {
            print("Failed to save config: \(error)")
        }
    }
}
