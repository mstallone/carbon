import AppKit
import Carbon.HIToolbox
import MenuHub
import MenuHubSparkle
import ServiceManagement

let appName = "Carbon"

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let hotKeys = HotKeys()
    private let preferences = ScreenshotPreferences()
    private var hub: MenuHub?
    private var thumbnail: ThumbnailPanel?
    private var isCapturing = false
    private var permissionWatch: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if CommandLine.arguments.contains("--unregister-login") { // used by uninstall.sh
            try? SMAppService.mainApp.unregister()
            NSApp.terminate(nil)
            return
        }
        // Yield the shared icon so Shift-Cmd-4 still fires while the menu is open.
        hub = MenuHub(symbol: "viewfinder.rectangular", yieldsIcon: true, updater: SparkleUpdater()) { self.section }
        hotKeys.register(kVK_ANSI_4, modifiers: cmdKey | shiftKey) { [weak self] pressed in if pressed { self?.capture() } }
        if SMAppService.mainApp.status == .notRegistered { try? SMAppService.mainApp.register() }
        if !ScreenRecording.isGranted { explainPermission() }
    }

    // MARK: Menu

    /// Rebuilt each time the menu opens so permission, thumbnail, and login states stay current.
    private var section: MenuSection {
        let canRecord = ScreenRecording.isGranted
        var items: [MenuItem] = []
        if !canRecord {
            items += [.action("Allow Screen Recording…") { self.explainPermission() },
                      .alternate("Reset Screen Recording Permission…") { self.resetPermission() },
                      .separator]
        }
        items += [
            .action("Show Floating Thumbnail", isOn: preferences.showsThumbnail) { self.preferences.showsThumbnail.toggle() },
            .action("Open at Login", isOn: SMAppService.mainApp.status == .enabled) { self.toggleLogin() },
        ]
        let header = canRecord ? nil : MenuHeader(title: appName, detail: .message("Needs Screen Recording permission."))
        return MenuSection(header: header, items: items, isActive: canRecord)
    }

    private func toggleLogin() {
        do { try SMAppService.mainApp.status == .enabled ? SMAppService.mainApp.unregister() : SMAppService.mainApp.register() }
        catch { NSApp.presentError(error) }
    }

    private func resetPermission() { ScreenRecording.reset(); relaunch() }

    // MARK: Capture

    /// Runs interactive capture, then shows the thumbnail on the display under the pointer.
    private func capture() {
        guard !isCapturing else { return }
        guard ScreenRecording.isGranted else { explainPermission(); return }
        thumbnail?.dismiss()
        isCapturing = true
        Task {
            defer { isCapturing = false }
            guard let shot = await Capture.interactive(preferences: preferences), preferences.showsThumbnail,
                  let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main
            else { return }
            thumbnail = ThumbnailPanel(shot, on: screen)
            thumbnail?.present()
        }
    }

    // MARK: Permission

    private func explainPermission() {
        hub?.update() // fades the icon, if the permission was just found missing
        ScreenRecording.request()
        let alert = NSAlert()
        alert.messageText = "\(appName) needs Screen Recording permission"
        alert.informativeText = """
            Turn on \(appName) under Privacy & Security › Screen & System Audio Recording. \(appName) will relaunch automatically once enabled.

            If the switch is already on, macOS is holding a stale permission entry: click Reset, then turn it on again.
            """
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Reset")
        alert.addButton(withTitle: "Later")
        NSApp.activate(ignoringOtherApps: true)
        switch alert.runModal() {
        case .alertFirstButtonReturn: ScreenRecording.openSettings(); watchForPermissions()
        case .alertSecondButtonReturn: resetPermission()
        default: watchForPermissions()
        }
    }

    /// Polls until the permission is on. It takes effect only after a relaunch.
    private func watchForPermissions() {
        permissionWatch?.invalidate()
        permissionWatch = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] timer in
            guard ScreenRecording.isGranted else { return }
            timer.invalidate()
            Task { @MainActor in self?.relaunch() }
        }
    }

    private func relaunch() {
        let shell = Process()
        shell.executableURL = URL(fileURLWithPath: "/bin/sh")
        shell.arguments = ["-c", "sleep 0.6; /usr/bin/open -a \"\(Bundle.main.bundlePath)\""]
        try? shell.run()
        NSApp.terminate(nil)
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
