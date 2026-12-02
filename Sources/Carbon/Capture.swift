import AppKit

struct Screenshot {
    let url: URL
    let image: NSImage   // sized in points, so `image.size` is what the built-in tool would report
}

@MainActor
enum Capture {
    /// Apple's own interactive capture: drag for an area, Space for a window, Escape to cancel. The tool
    /// names nothing itself when given a path, so the file gets Apple's name here; it does mark the file as
    /// a screenshot and hide its extension. Returns nil when the user cancels.
    static func interactive(preferences: ScreenshotPreferences) async -> Screenshot? {
        let url = preferences.newFileURL()
        var arguments = ["-i", "-x", "-t", preferences.fileExtension] // interactive, no sound
        if !preferences.includesWindowShadow { arguments.append("-o") }
        arguments.append(url.path)
        await run("/usr/sbin/screencapture", arguments)
        guard let data = try? Data(contentsOf: url), let rep = NSBitmapImageRep(data: data) else { return nil }
        return publish(rep, at: url)
    }

    /// Puts the image on the clipboard as PNG and TIFF (what the built-in clipboard shortcut provides) and
    /// wraps it up.
    private static func publish(_ rep: NSBitmapImageRep, at url: URL) -> Screenshot {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        if let png = rep.representation(using: .png, properties: [:]) { pasteboard.setData(png, forType: .png) }
        if let tiff = rep.tiffRepresentation { pasteboard.setData(tiff, forType: .tiff) }
        let image = NSImage(size: rep.size)
        image.addRepresentation(rep)
        return Screenshot(url: url, image: image)
    }

    private static func run(_ executable: String, _ arguments: [String]) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            process.terminationHandler = { _ in continuation.resume() }
            do { try process.run() } catch { continuation.resume() }
        }
    }
}
