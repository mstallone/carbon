import AppKit

/// Where screenshots go unless another folder is chosen: Screenshots on the Desktop, marked with a camera
/// so it stands out among the folders around it.
@MainActor
enum ScreenshotsFolder {
    static let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop/Screenshots", isDirectory: true)
    private static let iconWasSetKey = "screenshots-folder-icon-set"

    /// Makes the folder if it is missing. It gets its icon when Carbon makes it, and once if it was already
    /// there, so an icon the user later changes or removes stays that way.
    /// If it can't be made, the capture reports that it couldn't save.
    static func prepare() {
        var isDirectory: ObjCBool = false
        let existed = FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)
        if existed && !isDirectory.boolValue { return } // a file by that name
        if !existed { try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }
        guard !existed || !UserDefaults.standard.bool(forKey: iconWasSetKey) else { return }
        if NSWorkspace.shared.setIcon(icon, forFile: url.path) { UserDefaults.standard.set(true, forKey: iconWasSetKey) }
    }

    /// The system's folder with a camera pressed into its front, the way Apple marks its own special folders.
    private static var icon: NSImage {
        let side: CGFloat = 512
        let glyph = NSImage(systemSymbolName: "camera.viewfinder", accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: side * 0.30, weight: .medium)
                .applying(.init(paletteColors: [NSColor(white: 0, alpha: 0.28)])))
        return NSImage(size: NSSize(width: side, height: side), flipped: false) { bounds in
            NSWorkspace.shared.icon(for: .folder).draw(in: bounds)
            if let glyph {
                glyph.draw(in: NSRect(x: (side - glyph.size.width) / 2, y: side * 0.40 - glyph.size.height / 2,
                                      width: glyph.size.width, height: glyph.size.height))
            }
            return true
        }
    }
}
