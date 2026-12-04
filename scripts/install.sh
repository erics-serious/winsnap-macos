#!/usr/bin/env bash
#
# Builds WinSnap and installs it in /Applications (or ~/Applications when
# /Applications is not writable). No administrator password is required.
#
set -euo pipefail

cd "$(dirname "$0")/.."

BUNDLE_ID="io.github.erics-serious.winsnap"

scripts/build-app.sh

if [ -w /Applications ]; then
    DEST="/Applications"
else
    DEST="${HOME}/Applications"
    mkdir -p "${DEST}"
fi

# Quit a running copy before replacing it.
if pgrep -x WinSnap >/dev/null; then
    echo "▸ Quitting the running WinSnap…"
    osascript -e "tell application id \"${BUNDLE_ID}\" to quit" >/dev/null 2>&1 || pkill -x WinSnap || true
    sleep 1
fi

if [ -d "${DEST}/WinSnap.app" ]; then
    # Every build has a new (ad-hoc) signature, which silently invalidates the
    # previous Accessibility approval. Reset it so macOS asks again cleanly.
    tccutil reset Accessibility "${BUNDLE_ID}" >/dev/null 2>&1 || true
    rm -rf "${DEST}/WinSnap.app"
fi

echo "▸ Installing to ${DEST}…"
ditto build/WinSnap.app "${DEST}/WinSnap.app"
xattr -dr com.apple.quarantine "${DEST}/WinSnap.app" 2>/dev/null || true

open "${DEST}/WinSnap.app"
echo "✓ WinSnap installed in ${DEST} and started."
echo "  Allow it in System Settings › Privacy & Security › Accessibility when asked."
