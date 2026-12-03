#!/bin/zsh
# Local development install: builds Carbon.app, signs it with your Apple Development identity
# (so the Screen Recording grant survives rebuilds), installs it to /Applications, hands it Shift-Cmd-4,
# and relaunches it. Releases are built by CI from a tag (see README).
#   ./build.sh            build, install, launch
#   ./build.sh --no-launch  build and install; Carbon is left not running
#   ./build.sh --replace  also overwrite a Developer ID (release) copy in /Applications
set -euo pipefail
cd "$(dirname "$0")"
APP=/Applications/Carbon.app

# A release build is signed with Developer ID and the hardened runtime; a development build signed with
# Developer ID, for want of another identity, has no hardened runtime.
# grep without -q: with pipefail, -q would exit early and turn codesign's broken pipe into a false negative.
if [[ -d "$APP" && "$*" != *--replace* ]] && codesign -dvv "$APP" 2>&1 | grep '^Authority=Developer ID Application' >/dev/null \
    && codesign -dvv "$APP" 2>&1 | grep -E '^CodeDirectory .*flags=.*runtime' >/dev/null; then
  echo "$APP is a release build. Pass --replace to overwrite it with a development build." >&2
  exit 1
fi

swift build -c release
Scripts/build-app.sh "$(swift build -c release --show-bin-path)/Carbon" .build/Carbon.app
# Quit this user's running copy before its bundle is replaced: up to five seconds to leave, then it is killed.
pkill -u "$(id -u)" -x Carbon 2>/dev/null || true
for _ in {1..50}; do pgrep -u "$(id -u)" -x Carbon >/dev/null || break; sleep 0.1; done
pkill -9 -u "$(id -u)" -x Carbon 2>/dev/null || true
rm -rf "$APP" && cp -R .build/Carbon.app "$APP"

# Apple Development if there is one, else Developer ID. Without an identity grep finds nothing, which must not
# end the script: the app is then signed ad hoc.
IDENTITIES="$(security find-identity -v -p codesigning 2>/dev/null || true)"
SIGN_ID="$(grep -oE '"Apple Development[^"]*"' <<<"$IDENTITIES" | head -1 | tr -d '"' || true)"
[[ -n "$SIGN_ID" ]] || SIGN_ID="$(grep -oE '"Developer ID Application[^"]*"' <<<"$IDENTITIES" | head -1 | tr -d '"' || true)"
Scripts/sign.sh "$APP" "${SIGN_ID:--}"

Scripts/install-shortcuts.sh --quiet
[[ "$*" == *--no-launch* ]] || open -a "$APP"
echo "Carbon installed at $APP (signed: ${SIGN_ID:-ad-hoc})"
