import AppKit

/// Finds your artwork. Looks in three places, first match wins:
///   1. ~/Library/Application Support/PomodoroPet/   (drop a file here to override, no rebuild needed)
///   2. inside the .app bundle (Contents/Resources)  (copied there by build-app.sh from Assets/)
///   3. ./Assets/ next to the project                (used when you run with `swift run`)
/// If nothing is found, the app falls back to the built-in drawn pet / gradient.
///
/// File names it looks for:  pet.png   and   lock-background.jpg (or .png / .jpeg)
enum Assets {
    static func image(named name: String) -> NSImage? {
        for url in candidateURLs(for: name) {
            if FileManager.default.fileExists(atPath: url.path),
               let image = NSImage(contentsOf: url) {
                return image
            }
        }
        return nil
    }

    private static func candidateURLs(for name: String) -> [URL] {
        let extensions = ["png", "jpg", "jpeg"]
        var folders: [URL] = []

        let support = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PomodoroPet", isDirectory: true)
        folders.append(support)

        if let resources = Bundle.main.resourceURL {
            folders.append(resources)
        }

        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        folders.append(cwd.appendingPathComponent("Assets", isDirectory: true))

        var urls: [URL] = []
        for folder in folders {
            for ext in extensions {
                urls.append(folder.appendingPathComponent("\(name).\(ext)"))
            }
        }
        return urls
    }
}

/// Easy-to-tweak numbers for how things look.
enum Appearance {
    /// How dark the veil over the lock-screen image is. 0 = your image untouched, 1 = solid black.
    /// Raise this if the text is hard to read on a bright image.
    static let lockOverlayOpacity: CGFloat = 0.45

    /// Longest side of the pet image, in points, inside its 148pt window.
    static let petImageSize: CGFloat = 96

    /// Fallback lock-screen gradient (used only when there's no background image).
    static let lockGradientTop = NSColor(red: 0.10, green: 0.14, blue: 0.20, alpha: 1)
    static let lockGradientBottom = NSColor(red: 0.03, green: 0.04, blue: 0.06, alpha: 1)
}
