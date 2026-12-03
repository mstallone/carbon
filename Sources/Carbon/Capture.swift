import AppKit

struct Screenshot {
    let url: URL
    let image: NSImage   // sized in points
}

struct CaptureError: LocalizedError {
    let errorDescription: String?
}

@MainActor
enum Capture {
    /// Runs Apple's interactive capture (drag for an area, Space for a window, Escape to cancel).
    /// screencapture marks the file as a screenshot and hides its extension; we supply the filename.
    /// Copies the picture to the clipboard as PNG and TIFF (matching Ctrl-Shift-Cmd-4).
    /// Returns nil if the user cancels, and throws if the picture could not be saved.
    static func interactive(preferences: ScreenshotPreferences) async throws -> Screenshot? {
        let url = preferences.newFileURL()
        let type = preferences.fileExtension
        var arguments = ["-i", "-x", "-t", type] // interactive, no sound
        if !preferences.includesWindowShadow { arguments.append("-o") }
        arguments.append(url.path)
        let complaint = await run("/usr/sbin/screencapture", arguments)
        // Encoding a large capture takes up to a second, so it stays off the main thread.
        guard let loaded = await Task.detached(operation: { load(url, type: type) }).value else {
            // screencapture exits 0 whether it was cancelled or could not save. Only its complaint tells them apart.
            if !complaint.isEmpty { throw CaptureError(errorDescription: complaint) }
            if FileManager.default.fileExists(atPath: url.path) {
                throw CaptureError(errorDescription: "The picture was saved to \(url.path) but could not be read back to copy it.")
            }
            return nil
        }
        if loaded.png != nil || loaded.tiff != nil { // never empty the clipboard for nothing
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            if let png = loaded.png { pasteboard.setData(png, forType: .png) }
            if let tiff = loaded.tiff { pasteboard.setData(tiff, forType: .tiff) }
        }
        return Screenshot(url: url, image: loaded.image)
    }

    /// A PNG or TIFF file goes to the clipboard as it is.
    private nonisolated static func load(_ url: URL, type: String) -> (image: NSImage, png: Data?, tiff: Data?)? {
        guard let data = try? Data(contentsOf: url), let rep = NSBitmapImageRep(data: data) else { return nil }
        let image = NSImage(size: rep.size)
        image.addRepresentation(rep)
        return (image, type == "png" ? data : rep.representation(using: .png, properties: [:]),
                type == "tiff" ? data : rep.tiffRepresentation)
    }

    /// Runs to the end and returns what the tool wrote to standard error.
    private static func run(_ executable: String, _ arguments: [String]) async -> String {
        await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
            let process = Process()
            let errors = Pipe()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            process.standardError = errors
            do { try process.run() } catch { return continuation.resume(returning: error.localizedDescription) }
            // Read while it runs, not once it has ended: a tool that fills the pipe waits for a reader.
            DispatchQueue.global().async {
                let text = String(decoding: (try? errors.fileHandleForReading.readToEnd()) ?? Data(), as: UTF8.self)
                process.waitUntilExit()
                continuation.resume(returning: text.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        }
    }
}
