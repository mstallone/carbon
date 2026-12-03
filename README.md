# Carbon

Makes Shift-Cmd-4 save a screenshot to a file and copy it to the clipboard at the same time. macOS
offers one or the other: Shift-Cmd-4 saves a file, Ctrl-Shift-Cmd-4 copies.

## What Carbon does

- Starts Apple's interactive capture (`screencapture -i`) on Shift-Cmd-4, keeping the built-in
  crosshair and controls: drag to select, Space for a window, Escape to cancel.
- Saves to a Screenshots folder on the Desktop, which it creates and marks with a camera icon, or
  to the folder chosen under Save To in its menu. Files use Apple's naming, and the image is copied
  to the clipboard as PNG and TIFF.
- Shows a floating thumbnail in the bottom-right corner of the display under the pointer. Click to
  open; drag into another app.
- Shares one menu-bar icon, menu, and update check with other [MenuHub](https://github.com/mstallone/menuhub)
  apps (such as [MXSwipe](https://github.com/mstallone/mxswipe)).

The other settings are shared with `com.apple.screencapture`, so Screenshot › Options works as usual
for them: `name`, `include-date`, `type` (png, jpg, tiff), `disable-shadow`, and `show-thumbnail`.
Carbon reads them, and Show Floating Thumbnail in its menu changes `show-thumbnail` for both.
The save folder is Carbon's own setting; Apple's `location` is not used.

### Permission

Carbon needs Screen Recording permission because macOS holds `screencapture` to the permission of
the app that launches it. It prompts on launch, and its menu shows when the permission is missing.
If the switch is on in System Settings but captures fail, the stored entry no longer matches the
app's signature: hold Option in the menu and choose Reset Screen Recording Permission.

## Install

Download `Carbon-<version>-macOS.zip` from the [latest release](https://github.com/mstallone/carbon/releases/latest),
unzip, and move `Carbon.app` to `/Applications`. It is a universal, Developer ID-signed, notarized
binary for macOS 27.2 or later and updates automatically through [Sparkle](https://sparkle-project.org).

Disable the built-in shortcut so Carbon can claim Shift-Cmd-4: run `Scripts/install-shortcuts.sh`
from a checkout, or untick "Save picture of selected area as a file" under System Settings ›
Keyboard › Keyboard Shortcuts › Screenshots. Other screenshot shortcuts are left untouched.

`./uninstall.sh` removes the app and restores the built-in shortcut.

### Coming from RetinaShot

Carbon is RetinaShot under a new name and bundle ID, so RetinaShot does not update itself to it. Quit
RetinaShot, delete it from `/Applications`, and install Carbon. If you ran RetinaShot's shortcut
script, tick "Copy picture of selected area to the clipboard" again under System Settings › Keyboard ›
Keyboard Shortcuts › Screenshots: Carbon leaves Ctrl-Shift-Cmd-4 to macOS.

## Building

`./build.sh` builds with SwiftPM, signs with an Apple Development identity so the Screen Recording
grant survives rebuilds, installs to `/Applications`, disables the built-in shortcut, and launches.
It refuses to overwrite a release build unless given `--replace`.

    Sources/Carbon/main.swift               app lifecycle, menu, capture flow, permission dialog
    Sources/Carbon/Capture.swift            runs screencapture, copies the result to the clipboard
    Sources/Carbon/Thumbnail.swift          floating preview
    Sources/Carbon/HotKeys.swift            global hot keys
    Sources/Carbon/Preferences.swift        the save folder, and com.apple.screencapture settings
    Sources/Carbon/ScreenshotsFolder.swift  the default folder and its icon
    Sources/Carbon/Permission.swift         Screen Recording permission helpers
    Tests/CarbonTests                       file naming and thumbnail sizing
    Resources/Info.plist                    bundle template; version is stamped at build time
    Tools/make-icon.swift                   renders the app icon
    Tools/export-identity.swift             exports a signing identity from the keychain as a .p12
    Scripts/build-app.sh                    stages Carbon.app from a built binary, with Sparkle
    Scripts/sign.sh                         signs the app and Sparkle inside out
    Scripts/build-release.sh                CI: universal build, Developer ID, notarize, staple, zip
    Scripts/generate-appcast.sh             CI: signed Sparkle appcast for the release
    Scripts/install-shortcuts.sh            hands Shift-Cmd-4 to Carbon
    Scripts/set-release-secrets.sh          one-time GitHub Actions secret setup

## Releasing

The tag is the version. Pushing `vMAJOR.MINOR.PATCH` runs the Release workflow: universal build,
Developer ID signature with hardened runtime and timestamp, notarization, stapling, Gatekeeper
check, and a GitHub Release with the zip, its SHA-256, and a signed Sparkle `appcast.xml`.

    git tag -m "Carbon X.Y.Z" vX.Y.Z && git push origin vX.Y.Z

Secrets are set once with `Scripts/set-release-secrets.sh <issuer-id>`, which exports the Developer
ID identity and Sparkle key from the login keychain and reads the App Store Connect key from
`~/.appstoreconnect/private_keys`:

| Secret | Contents |
|---|---|
| `DEVELOPER_ID_CERTIFICATE_BASE64` | base64 of the Developer ID Application `.p12` |
| `DEVELOPER_ID_CERTIFICATE_PASSWORD` | its export password |
| `APPLE_NOTARY_PRIVATE_KEY_BASE64` | base64 of the App Store Connect API key (`.p8`) |
| `APPLE_NOTARY_KEY_ID` | that key's ID |
| `APPLE_NOTARY_ISSUER_ID` | the App Store Connect issuer ID |
| `SPARKLE_ED_PRIVATE_KEY` | EdDSA key from Sparkle's `generate_keys --account cc.stallone.retinashot` (the keychain account keeps the app's former name) |

The public half of the Sparkle key is `SUPublicEDKey` in `Resources/Info.plist`. Installed copies
accept only updates signed with that key and the same Developer ID team, so keep a backup of both.

## License

MIT. See [LICENSE](LICENSE).
