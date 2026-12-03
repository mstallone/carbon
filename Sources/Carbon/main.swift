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
    private var isModal = false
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
        if preferences.chosenDirectory == nil { ScreenshotsFolder.prepare() } // now, so the first capture doesn't wait for the icon
        // Opens at login from the first launch on. After that the menu item decides, so turning it off sticks.
        if !UserDefaults.standard.bool(forKey: "login-item-offered") {
            UserDefaults.standard.set(true, forKey: "login-item-offered")
            if SMAppService.mainApp.status == .notRegistered { try? SMAppService.mainApp.register() }
        }
        if !ScreenRecording.isGranted { explainPermission() }
    }

    // MARK: Menu

    /// Rebuilt each time the menu opens so permission, thumbnail, and login states stay current. An action that
    /// changes the menu also shares it at once: a click on a menu drawn from an older description is dropped.
    private var section: MenuSection {
        let canRecord = ScreenRecording.isGranted
        var items: [MenuItem] = []
        if !canRecord {
            items += [.action("Allow Screen Recording…") { self.explainPermission() },
                      .alternate("Reset Screen Recording Permission…") { self.resetPermission() },
                      .separator]
        }
        let chosen = preferences.chosenDirectory
        var folders: [MenuItem] = [.action("Screenshots on Desktop", isOn: chosen == nil) { self.save(to: nil) }]
        if let chosen { folders.append(.action(chosen.lastPathComponent, isOn: true) {}) }
        folders += [.separator, .action("Other Location…") { self.chooseFolder() }]
        items += [
            .submenu("Save To", subtitle: chosen?.lastPathComponent ?? "Screenshots", items: folders),
            .action("Show Floating Thumbnail", isOn: preferences.showsThumbnail) {
                self.preferences.showsThumbnail.toggle()
                self.hub?.update()
            },
            .action("Open at Login", isOn: SMAppService.mainApp.status == .enabled) { self.toggleLogin() },
        ]
        let header = canRecord ? nil : MenuHeader(title: appName, detail: .message("Needs Screen Recording permission."))
        return MenuSection(header: header, items: items, isActive: canRecord)
    }

    /// Switched off in System Settings, only the user can switch it back on there: registering fails then, and
    /// System Settings is opened instead of an error shown over it.
    private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            switch service.status {
            case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
            case .enabled: try service.unregister()
            default: try service.register()
            }
        } catch {
            if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            else { soon { _ = self.modal { NSAlert(error: error).runModal() } } }
        }
        hub?.update()
    }

    private func chooseFolder() {
        soon {
            guard !self.isCapturing else { return } // a capture's own alert comes first
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.canCreateDirectories = true
            panel.prompt = "Choose"
            panel.message = "Choose where \(appName) saves screenshots."
            panel.directoryURL = self.preferences.chosenDirectory ?? ScreenshotsFolder.url
            if self.modal({ panel.runModal() }) == .OK, let url = panel.url { self.save(to: url) }
        }
    }

    /// Choosing the Screenshots folder itself counts as the default, so the menu doesn't list it twice.
    private func save(to folder: URL?) {
        let isDefault = folder?.standardizedFileURL.path == ScreenshotsFolder.url.path
        preferences.chosenDirectory = isDefault ? nil : folder
        if preferences.chosenDirectory == nil { ScreenshotsFolder.prepare() }
        hub?.update()
    }

    /// Runs on the next pass of the run loop. Every dialog is opened this way, never from where it was asked for.
    /// A dialog opened inside a Task holds up every other task until it closes, the permission watch's relaunch
    /// among them; one opened inside a menu click from another app's menu holds up every later message from the
    /// menu the same way.
    private func soon(_ work: @escaping @MainActor () -> Void) {
        RunLoop.main.perform(inModes: [.common]) { MainActor.assumeIsolated(work) }
    }

    /// One dialog at a time. The hot key, and clicks in the menu another app is showing, arrive while one is up.
    private func modal(_ run: () -> NSApplication.ModalResponse) -> NSApplication.ModalResponse? {
        guard !isModal else { return nil }
        isModal = true
        defer { isModal = false }
        NSApp.activate(ignoringOtherApps: true)
        return run()
    }

    private func resetPermission() { ScreenRecording.reset(); relaunch() }

    // MARK: Capture

    /// Runs interactive capture, then shows the thumbnail on the display under the pointer.
    private func capture() {
        guard !isCapturing, !isModal else { return }
        guard ScreenRecording.isGranted else { explainPermission(); return }
        thumbnail?.close() // at once, so it can't be in the picture
        thumbnail = nil
        isCapturing = true
        Task {
            defer { isCapturing = false }
            do {
                guard let shot = try await Capture.interactive(preferences: preferences), preferences.showsThumbnail,
                      let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
                          ?? NSScreen.main ?? NSScreen.screens.first
                else { return }
                let panel = ThumbnailPanel(shot, on: screen)
                // Let go of the panel once it is gone: it holds the full-size picture.
                panel.onClose = { [weak panel] in if self.thumbnail === panel { self.thumbnail = nil } }
                thumbnail = panel
                panel.present()
            } catch {
                soon {
                    let alert = NSAlert()
                    alert.messageText = "\(appName) couldn't save the screenshot"
                    alert.informativeText = error.localizedDescription
                    _ = self.modal { alert.runModal() }
                }
            }
        }
    }

    // MARK: Permission

    private func explainPermission() {
        soon {
            guard !self.isModal else { return }
            self.hub?.update() // fades the icon, if the permission was just found missing
            ScreenRecording.request()
            self.watchForPermissions() // before the alert, so turning the permission on relaunches with the alert still up
            let alert = NSAlert()
            alert.messageText = "\(appName) needs Screen Recording permission"
            alert.informativeText = """
                Turn on \(appName) under Privacy & Security › Screen & System Audio Recording. \(appName) will relaunch automatically once enabled.

                If the switch is already on, macOS is holding a stale permission entry: click Reset, then turn it on again.
                """
            alert.addButton(withTitle: "Open System Settings")
            alert.addButton(withTitle: "Reset")
            alert.addButton(withTitle: "Later")
            switch self.modal({ alert.runModal() }) {
            case .alertFirstButtonReturn: ScreenRecording.openSettings()
            case .alertSecondButtonReturn: self.resetPermission()
            default: break
            }
        }
    }

    /// Polls until the permission is on. It takes effect only after a relaunch.
    private func watchForPermissions() {
        permissionWatch?.invalidate()
        let watch = Timer(timeInterval: 1.5, repeats: true) { [weak self] timer in
            guard ScreenRecording.isGranted else { return }
            timer.invalidate()
            MainActor.assumeIsolated { self?.relaunch() }
        }
        RunLoop.main.add(watch, forMode: .common) // common, so it also fires while an alert is up
        permissionWatch = watch
    }

    /// Reopens the app once this process is gone, since a second copy can't start before then.
    private func relaunch() {
        let shell = Process()
        shell.executableURL = URL(fileURLWithPath: "/bin/sh")
        shell.arguments = ["-c", #"while kill -0 "$1" 2>/dev/null; do sleep 0.1; done; exec /usr/bin/open "$2""#, "sh",
                           String(ProcessInfo.processInfo.processIdentifier), Bundle.main.bundlePath]
        try? shell.run()
        if NSApp.modalWindow != nil { NSApp.abortModal() } // any dialog, not only ours: quitting waits behind one
        NSApp.terminate(nil)
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() } // the app holds its delegate weakly
}
