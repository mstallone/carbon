import AppKit

/// The folder is Carbon's own setting. The rest is shared with `com.apple.screencapture` (Screenshot › Options)
/// so Carbon matches the built-in shortcut: read from it, and the thumbnail switch is written back to it.
@MainActor
struct ScreenshotPreferences {
    private let defaults = UserDefaults(suiteName: "com.apple.screencapture")
    private static let locationKey = "location"

    /// The folder chosen in the menu, or nil for Screenshots on the Desktop. A chosen folder that no longer
    /// exists counts as not chosen.
    var chosenDirectory: URL? {
        get {
            guard let path = UserDefaults.standard.string(forKey: Self.locationKey) else { return nil }
            var isDirectory: ObjCBool = false
            return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
                ? URL(fileURLWithPath: path, isDirectory: true) : nil
        }
        nonmutating set { UserDefaults.standard.set(newValue?.path, forKey: Self.locationKey) }
    }

    /// A slash would name a subfolder, so it becomes the colon that Finder shows as a slash.
    var baseName: String {
        let name = (defaults?.string(forKey: "name") ?? "").replacingOccurrences(of: "/", with: ":")
        return name.isEmpty ? "Screenshot" : name
    }
    var includesDate: Bool { bool("include-date", default: true) }
    var includesWindowShadow: Bool { !bool("disable-shadow", default: false) }

    var showsThumbnail: Bool {
        get { bool("show-thumbnail", default: true) }
        nonmutating set { defaults?.set(newValue, forKey: "show-thumbnail") }
    }

    var fileExtension: String {
        switch (defaults?.string(forKey: "type") ?? "png").lowercased() {
        case "jpg", "jpeg": return "jpg"
        case "tiff", "tif": return "tiff"
        default: return "png"
        }
    }

    /// A fresh, non-colliding file URL named like Apple's: "Screenshot 2026-09-25 at 1.02.03 PM.png".
    func newFileURL() -> URL {
        let name = Self.fileName(base: baseName, date: includesDate ? Date() : nil)
        let ext = fileExtension
        let chosen = chosenDirectory
        if chosen == nil { ScreenshotsFolder.prepare() }
        let directory = chosen ?? ScreenshotsFolder.url
        var url = directory.appendingPathComponent("\(name).\(ext)")
        var n = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = directory.appendingPathComponent("\(name) \(n).\(ext)")
            n += 1
        }
        return url
    }

    nonisolated static func fileName(base: String, date: Date?, timeZone: TimeZone = .current) -> String {
        guard let date else { return base }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US")
        f.timeZone = timeZone
        f.dateFormat = "yyyy-MM-dd 'at' h.mm.ss a"
        return base + " " + f.string(from: date)
    }

    /// Read the way macOS reads it: `defaults write` without `-bool` stores the string "true".
    private func bool(_ key: String, default value: Bool) -> Bool {
        guard let defaults, defaults.object(forKey: key) != nil else { return value }
        return defaults.bool(forKey: key)
    }
}
