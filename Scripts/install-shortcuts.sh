#!/bin/zsh
# Hands Shift-Cmd-4 to Carbon by turning off the built-in shortcut (System Settings › Keyboard ›
# Keyboard Shortcuts › Screenshots), and gives Ctrl-Shift-Cmd-4 back to macOS, which earlier versions
# also took. Idempotent. Undo with ./uninstall.sh.
set -euo pipefail
set_hotkey() { # $1 = symbolic hot key id, $2 = modifier mask, $3 = true or false
  defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add "$1" \
    "<dict><key>enabled</key><$3/><key>value</key><dict><key>parameters</key><array><integer>52</integer><integer>21</integer><integer>$2</integer></array><key>type</key><string>standard</string></dict></dict>"
}
set_hotkey 30 1179648 false  # Shift-Cmd-4: save picture of selected area as a file
set_hotkey 31 1441792 true   # Ctrl-Shift-Cmd-4: copy picture of selected area to the clipboard
/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u
[[ "${1:-}" == "--quiet" ]] || echo "Built-in Shift-Cmd-4 shortcut disabled."
