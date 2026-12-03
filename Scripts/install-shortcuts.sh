#!/bin/zsh
# Disables the built-in Shift-Cmd-4 shortcut (System Settings › Keyboard › Keyboard Shortcuts ›
# Screenshots) so Carbon can claim it. The other screenshot shortcuts are not touched. Idempotent; undo
# with ./uninstall.sh.
set -euo pipefail
# 30 is "Save picture of selected area as a file".
defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add 30 \
  "<dict><key>enabled</key><false/><key>value</key><dict><key>parameters</key><array><integer>52</integer><integer>21</integer><integer>1179648</integer></array><key>type</key><string>standard</string></dict></dict>"
/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u
[[ "${1:-}" == "--quiet" ]] || echo "Built-in Shift-Cmd-4 shortcut disabled."
