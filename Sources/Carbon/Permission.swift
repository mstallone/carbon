import AppKit

/// Screen Recording permission helpers. macOS holds `screencapture` to the launching app's permission.
enum ScreenRecording {
    static var isGranted: Bool { CGPreflightScreenCaptureAccess() }

    /// Adds the app to the Screen Recording list (and shows the system prompt the first time).
    static func request() { CGRequestScreenCaptureAccess() }

    static func openSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
    }

    /// Clears this app's entry. Needed if the entry goes stale, e.g. after the app's code signature changes.
    static func reset() {
        guard let bundleID = Bundle.main.bundleIdentifier else { return } // never reset without naming this app
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        p.arguments = ["reset", "ScreenCapture", bundleID]
        try? p.run()
        p.waitUntilExit()
    }
}
