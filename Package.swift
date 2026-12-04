// swift-tools-version:5.9
//
// WinSnap — Windows 11-style window snapping for macOS.
//
// The package is split in two:
//   • WinSnapCore : pure geometry / decision logic (Foundation only, fully unit-tested).
//   • WinSnap     : the menu-bar app (AppKit, Accessibility API, Carbon hotkeys).
//
// Build the .app bundle with `make app` (see scripts/build-app.sh).

import PackageDescription

let package = Package(
    name: "WinSnap",
    platforms: [
        // macOS 13 Ventura is the first release with SMAppService (password-free login items).
        .macOS(.v13)
    ],
    products: [
        .executable(name: "WinSnap", targets: ["WinSnap"])
    ],
    targets: [
        .target(
            name: "WinSnapCore",
            path: "Sources/WinSnapCore"
        ),
        .executableTarget(
            name: "WinSnap",
            dependencies: ["WinSnapCore"],
            path: "Sources/WinSnap"
        ),
        .testTarget(
            name: "WinSnapCoreTests",
            dependencies: ["WinSnapCore"],
            path: "Tests/WinSnapCoreTests"
        ),
    ]
)
