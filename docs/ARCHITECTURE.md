# Architecture

WinSnap is a Swift Package with two targets:

| Target | Depends on | Role |
|---|---|---|
| `WinSnapCore` | Foundation only | Pure logic: layouts, geometry, edge detection, keyboard state machine. Covered by unit tests, builds on Linux too. |
| `WinSnap` | AppKit, ApplicationServices (Accessibility), Carbon (hotkeys), ServiceManagement | The menu-bar app. |

Keeping every decision in `WinSnapCore` means the hard-to-test parts (AppKit,
Accessibility) contain as little logic as possible.

```
Sources/
├── WinSnapCore/
│   ├── SnapLayout.swift      Layout definitions (halves, thirds, quarters…), LayoutSlot
│   ├── SnapGeometry.swift    Unit space → frames, gaps, coordinate flips, clamping
│   └── SnapPosition.swift    Snap positions, EdgeSnapResolver, KeyboardSnapLogic (Win+arrows)
└── WinSnap/
    ├── main.swift            Entry point (accessory app, no Dock icon)
    ├── App/
    │   ├── AppDelegate.swift     Wires features, starts/stops them from settings
    │   ├── Settings.swift        UserDefaults-backed preferences (cached in memory)
    │   ├── Permissions.swift     Accessibility permission prompt + wait
    │   ├── LaunchAtLogin.swift   SMAppService login item (LaunchAgent fallback)
    │   └── NativeTiling.swift    Optional disabling of macOS 15+ edge tiling
    ├── Accessibility/
    │   ├── AXUIElement+Helpers.swift  Typed wrappers over the C AX API
    │   ├── AXWindow.swift             A window of another app (frame, raise, minimize…)
    │   ├── WindowFinder.swift         Window under cursor / focused / Snap Assist candidates
    │   └── ScreenGeometry.swift       NSScreen ↔ AX coordinates, display lookup
    ├── Features/
    │   ├── WindowManager.swift            Snap / restore / minimize, pre-snap frame memory
    │   ├── DragSnapController.swift       Window-drag detection, edges, preview, snap bar
    │   ├── SnapBarController.swift        Layout bar at the top while dragging
    │   ├── ZoomButtonHoverController.swift  Opens the flyout on green-button hover
    │   ├── LayoutFlyoutController.swift   Snap Layouts flyout
    │   ├── SnapAssistController.swift     Fills the remaining zones after a snap
    │   └── HotkeyManager.swift            Carbon global hotkeys
    └── UI/
        ├── OverlayPanel.swift        Non-activating borderless panel + acrylic background
        ├── SnapPreviewWindow.swift   Translucent drop preview
        ├── LayoutPickerView.swift    Draws layouts, hit-tests zones, keyboard navigation
        ├── SnapAssistView.swift      Grid of window tiles
        └── StatusMenuController.swift  Menu-bar icon and settings menu
```

## Coordinate spaces

This is the #1 source of bugs in macOS window managers, so the rule is simple:

- **AX space** (top-left origin, y down) is used for *every* window frame and the
  cursor position. It is what the Accessibility API and Core Graphics use.
- **Cocoa space** (bottom-left origin, y up) is only used to position WinSnap's own
  panels. Convert with `ScreenGeometry.cocoaRect(fromAX:)` at the very last moment.
- Zones are expressed in **unit space** (fractions of a display's usable area,
  top-left origin) and turned into frames by `SnapGeometry.frame(for:in:gap:)`.

## Event flow

```
Global mouse events ──► DragSnapController ──► WindowManager.snap ──► onSnap ──► SnapAssistController
                    └─► ZoomButtonHover ──► LayoutFlyoutController ──┘
Carbon hotkeys ─────► WindowManager.handleKeyboardSnap / LayoutFlyoutController
```

### Detecting a window drag (no private API)

1. `leftMouseDown`: store the cursor position only.
2. First `leftMouseDragged`: one Accessibility lookup of the window under the
   initial position.
3. Following drag events: if the window's origin changed and its size did not,
   it is being dragged; if its size changed it is being resized; if nothing moved
   after a short distance, it is a text selection / file drag → ignore.
4. While dragging, only the cursor position is used (no AX call per event).
5. `leftMouseUp` over a target: snap 50 ms later (so the app finishes its own drag
   handling first).

### Performance rules

- Never call the Accessibility API on every mouse move.
- Timers only exist while a panel is open.
- Disabled features remove their event monitors.

## Why these APIs?

| Need | API | Why |
|---|---|---|
| Move other apps' windows | Accessibility (`AXUIElement`) | The only public way. Needs the Accessibility permission, no password. |
| Global hotkeys | Carbon `RegisterEventHotKey` | Official, zero cost while idle, needs no permission. |
| Mouse tracking | `NSEvent.addGlobalMonitorForEvents` | Passive (cannot block events), lightweight. |
| Start at login | `SMAppService.mainApp` | Official since macOS 13, per user, no password. |
| Window list / z-order | `CGWindowListCopyWindowInfo` | Bounds + owner PID readable without Screen Recording permission. |
