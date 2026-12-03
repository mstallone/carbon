#!/bin/zsh
# Removes Carbon and gives Shift-Cmd-4 back to macOS.
set -euo pipefail
# This user's copy gets up to five seconds to quit, then it is killed.
pkill -u "$(id -u)" -x Carbon 2>/dev/null || true
for _ in {1..50}; do pgrep -u "$(id -u)" -x Carbon >/dev/null || break; sleep 0.1; done
pkill -9 -u "$(id -u)" -x Carbon 2>/dev/null || true
# Failing to unregister the login item must not stop the rest.
[[ -d /Applications/Carbon.app ]] && { open -W -a /Applications/Carbon.app --args --unregister-login || true; }
defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add 30 \
  "<dict><key>enabled</key><true/><key>value</key><dict><key>parameters</key><array><integer>52</integer><integer>21</integer><integer>1179648</integer></array><key>type</key><string>standard</string></dict></dict>"
/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u
tccutil reset ScreenCapture cc.stallone.carbon >/dev/null 2>&1 || true
rm -rf /Applications/Carbon.app
defaults delete cc.stallone.carbon 2>/dev/null || true
echo "Carbon removed; built-in Shift-Cmd-4 restored."
