#!/usr/bin/env bash
#
# Builds build/WinSnap.app — a universal (Apple silicon + Intel) app bundle.
#
# Usage:  scripts/build-app.sh
# Env:    CODESIGN_IDENTITY  signing identity (default "-" = ad-hoc signature,
#                            enough to run on your own Mac)
#
set -euo pipefail

cd "$(dirname "$0")/.."

APP_NAME="WinSnap"
APP_DIR="build/${APP_NAME}.app"
IDENTITY="${CODESIGN_IDENTITY:--}"

echo "▸ Compiling (release)…"
# A universal build needs Xcode's build system; fall back to the native
# architecture when only the Command Line Tools are installed.
if swift build -c release --arch arm64 --arch x86_64 >/dev/null 2>&1; then
    BIN_DIR="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"
    echo "  universal binary (arm64 + x86_64)"
else
    swift build -c release
    BIN_DIR="$(swift build -c release --show-bin-path)"
    echo "  native binary ($(uname -m))"
fi

echo "▸ Assembling ${APP_DIR}…"
rm -rf "${APP_DIR}"
mkdir -p "${APP_DIR}/Contents/MacOS" "${APP_DIR}/Contents/Resources"
cp "${BIN_DIR}/${APP_NAME}" "${APP_DIR}/Contents/MacOS/${APP_NAME}"
cp Resources/Info.plist "${APP_DIR}/Contents/Info.plist"
printf 'APPL????' > "${APP_DIR}/Contents/PkgInfo"

if [ -d Resources/AppIcon.iconset ] && command -v iconutil >/dev/null; then
    iconutil -c icns Resources/AppIcon.iconset -o "${APP_DIR}/Contents/Resources/AppIcon.icns"
fi

echo "▸ Signing (identity: ${IDENTITY})…"
codesign --force --sign "${IDENTITY}" --timestamp=none "${APP_DIR}"
codesign --verify --strict "${APP_DIR}"

echo "✓ Built ${APP_DIR}"
