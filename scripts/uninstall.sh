#!/usr/bin/env bash
#
# Removes WinSnap, its login item, its preferences and its Accessibility entry.
#
set -euo pipefail

BUNDLE_ID="io.github.erics-serious.winsnap"

osascript -e "tell application id \"${BUNDLE_ID}\" to quit" >/dev/null 2>&1 || pkill -x WinSnap || true

rm -rf "/Applications/WinSnap.app" "${HOME}/Applications/WinSnap.app"
# Fallback login item (only exists if SMAppService registration failed).
rm -f "${HOME}/Library/LaunchAgents/${BUNDLE_ID}.plist"
defaults delete "${BUNDLE_ID}" >/dev/null 2>&1 || true
tccutil reset Accessibility "${BUNDLE_ID}" >/dev/null 2>&1 || true

echo "✓ WinSnap uninstalled."
