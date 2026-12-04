<p align="center">
  <img src="Resources/AppIcon.iconset/icon_128x128@2x.png" width="128" alt="WinSnap icon">
</p>

<h1 align="center">WinSnap</h1>

<p align="center">
  Windows 11-style window snapping and Snap Layouts for macOS.<br>
  Lightweight · native · open source · no administrator password.
</p>

<p align="center">
  <a href="#installation">Installation</a> ·
  <a href="#features">Features</a> ·
  <a href="#keyboard-shortcuts">Shortcuts</a> ·
  <a href="#building-from-source">Build</a> ·
  <a href="#version-française">Version française</a>
</p>

---

## Why WinSnap?

I have often struggled with managing windows on macOS: there is no drag-and-drop
window snapping like there is on Windows, and switching between multiple windows
and arranging them is cumbersome. So I created this tool to bring the Windows 11
window management I was used to to the Mac.

WinSnap is designed to be **lightweight, reliable and practical**: a small native
menu-bar app (no Electron, no background polling) that starts with your Mac and
stays out of the way.

## Features

Everything works like on Windows 11:

| Windows 11 | WinSnap on macOS |
|---|---|
| **Aero Snap** — drag a window to the left / right edge | Snaps to the left / right half, with an animated preview |
| Drag to a **corner** | Snaps to a quarter of the screen |
| Drag to the **top edge** | Maximizes the window (fills the screen, not macOS full screen) |
| **Snap bar** — drag a window near the top-center | A bar with every layout drops down; release over a zone |
| **Snap Layouts** — hover the maximize button | Hover the green ● button: the layouts flyout appears below it |
| **Win + Z** | <kbd>⌃</kbd><kbd>⌥</kbd><kbd>Z</kbd> opens Snap Layouts for the active window (arrows + Return) |
| **Snap Assist** | After a snap, pick the windows that fill the remaining zones |
| **Win + arrows** | <kbd>⌃</kbd><kbd>⌥</kbd> + arrows, with the same cycling rules |
| Drag a snapped window away | It gets its original size back |

Layouts offered (they depend on the screen size, as on Windows):

```
┌───┬───┐  ┌────┬──┐  ┌──┬──┬──┐  ┌───┬───┐  ┌───┬───┐  ┌─┬───┬─┐
│   │   │  │    │  │  │  │  │  │  │   ├───┤  ├───┼───┤  │ │   │ │
└───┴───┘  └────┴──┘  └──┴──┴──┘  └───┴───┘  └───┴───┘  └─┴───┴─┘
 halves    2/3 · 1/3   thirds*    ½ + ¼ + ¼   quarters   ¼·½·¼ **
```
<sub>\* displays ≥ 1920 pt wide · \*\* ultra-wide displays</sub>

Also:

- **Multi-display** aware (each display uses its own usable area; shortcuts move windows across displays).
- **Optional gap** between windows (menu › *Gap between windows*).
- **Starts automatically at login**, for your user only, without asking for a password.
- **Every feature can be turned on/off** from the menu-bar icon.

## Requirements

- macOS **13 Ventura or later** (Ventura, Sonoma, Sequoia, Tahoe…).
- Apple silicon or Intel (universal binary).

## Installation

### Option 1 — from source (recommended)

Requires Xcode or the Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/erics-serious/winsnap-macos.git
```

```bash
cd winsnap-macos && make install
```

`make install` builds the app, copies it to `/Applications` (or `~/Applications`)
and starts it. No `sudo`, no password.

### Option 2 — prebuilt app

Download `WinSnap.zip` from the [Releases](https://github.com/erics-serious/winsnap-macos/releases)
page (or from the latest CI run), unzip it and move `WinSnap.app` to `/Applications`.

The app is not notarized by Apple, so the first time macOS will refuse to open it:
right-click › **Open**, or run:

```bash
xattr -dr com.apple.quarantine /Applications/WinSnap.app
```

### First launch: one permission

WinSnap needs the **Accessibility** permission — the only way macOS lets an app
move and resize other apps' windows. macOS shows a prompt on first launch:

1. Click **Open System Settings**.
2. In *Privacy & Security › Accessibility*, switch **WinSnap** on.

That's it: WinSnap starts working immediately, no relaunch needed. It never asks
for Screen Recording, Input Monitoring or an administrator password.

> **macOS 15+**: macOS has its own edge tiling that reacts to the same gestures.
> On first launch WinSnap offers to turn it off (you can switch it back on from
> the WinSnap menu or in *System Settings › Desktop & Dock*).

### Launch at login

Enabled automatically on first launch (through `SMAppService`, the official
login-item API — no password). Toggle it from the menu: **Launch at login**.

### Uninstall

```bash
make uninstall
```

This removes the app, its login item, its settings and its Accessibility entry.

## Keyboard shortcuts

| Shortcut | Action |
|---|---|
| <kbd>⌃</kbd><kbd>⌥</kbd><kbd>←</kbd> | Snap left · again: right half of the display on the left (or of the same display) · from the right half: restore |
| <kbd>⌃</kbd><kbd>⌥</kbd><kbd>→</kbd> | Snap right · same rules, mirrored |
| <kbd>⌃</kbd><kbd>⌥</kbd><kbd>↑</kbd> | Maximize · half → top quarter · bottom quarter → half · top quarter → maximize |
| <kbd>⌃</kbd><kbd>⌥</kbd><kbd>↓</kbd> | Maximized → restore · half → bottom quarter · top quarter → half · otherwise minimize |
| <kbd>⌃</kbd><kbd>⌥</kbd><kbd>Z</kbd> | Snap Layouts for the active window (arrows, Return, Escape) |

In Snap Assist: click a window, or use the arrows + Return. Escape (or a click
elsewhere) closes it.

<kbd>⌃</kbd><kbd>⌥</kbd> (Control + Option) plays the role of the Windows key: <kbd>⌘</kbd>
+ arrows is already used by macOS for text navigation.

## Settings

Click the WinSnap icon in the menu bar:

- Snap by dragging to screen edges
- Snap layouts on maximize button hover (+ hover delay)
- Snap bar when dragging to the top
- Snap Assist
- Keyboard shortcuts
- Restore size when dragging a snapped window
- Gap between windows (0–16 pt)
- macOS built-in edge tiling (macOS 15+)
- Launch at login

## Performance

WinSnap is built to be invisible:

- **No polling.** It only reacts to mouse events the system already sends.
- **Accessibility calls are rare**: one lookup when a drag starts (plus a few
  until the window is seen moving), one when the pointer *rests* on a window —
  never on every mouse move.
- Disabled features remove their event monitors entirely.
- Native Swift/AppKit with no dependencies: nothing runs while you are not moving windows.

## Building from source

```bash
make build      # debug build
make test       # unit tests (geometry, layouts, shortcut logic)
make app        # build/WinSnap.app — release, universal binary
make run        # run the debug build from the terminal
```

Signing: the build is ad-hoc signed (`-`), which is enough to run on your own
Mac. Set `CODESIGN_IDENTITY="Developer ID Application: …"` to sign with your own
certificate.

> Each ad-hoc build has a new signature, so after rebuilding macOS forgets the
> Accessibility approval. `make install` resets the old entry so that macOS asks
> again cleanly; just switch WinSnap back on.

Want to contribute? Read [CONTRIBUTING.md](CONTRIBUTING.md) and
[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Troubleshooting

| Problem | Fix |
|---|---|
| Nothing happens | Check *System Settings › Privacy & Security › Accessibility*: WinSnap must be on. If it already is, switch it off and on again (this happens after a rebuild). |
| Windows snap twice / jump | macOS 15+ native tiling is on: turn it off from the WinSnap menu. |
| The macOS green-button menu appears too | Since macOS 15 the system shows its own menu on hover; WinSnap's flyout is drawn above it. Lower the hover delay in the menu if needed. |
| A shortcut does nothing | Another app may already use it (check the Console for "could not register hotkey"). |
| An app does not snap exactly | Some apps enforce a minimum size or a size step (terminals); WinSnap gets as close as the app allows. |

## License

[MIT](LICENSE) © erics-serious

---

## Version française

**WinSnap** apporte sur macOS la gestion des fenêtres de Windows 11 : snap par
glisser-déposer sur les bords de l'écran, dispositions (Snap Layouts) au survol du
bouton vert, barre de dispositions en haut de l'écran, Snap Assist et raccourcis
clavier. L'app est légère (Swift natif, aucune scrutation en arrière-plan), démarre
automatiquement avec le Mac et ne demande jamais de mot de passe administrateur.

**Pourquoi ?** J'ai souvent eu du mal à gérer mes fenêtres sous macOS : il n'y a pas
de glisser-déposer pour les ranger comme sous Windows, et passer d'une fenêtre à
l'autre ou les organiser est pénible. J'ai donc créé cet outil pour mieux gérer les
fenêtres.

### Installation rapide

Prérequis : macOS 13 ou plus récent et les outils de développement Xcode
(`xcode-select --install`).

```bash
git clone https://github.com/erics-serious/winsnap-macos.git
```

```bash
cd winsnap-macos && make install
```

Au premier lancement, macOS demande l'autorisation **Accessibilité** (la seule
nécessaire, sans mot de passe) : *Réglages Système › Confidentialité et sécurité ›
Accessibilité* → activer **WinSnap**. Sur macOS 15 ou plus récent, WinSnap propose
aussi de désactiver le « tiling » natif de macOS, qui réagirait aux mêmes gestes.

### Utilisation

- **Glisser une fenêtre** sur le bord gauche/droit → moitié d'écran ; dans un coin →
  quart ; en haut → plein écran (agrandie) ; vers le haut-centre → barre de dispositions.
- **Survoler le bouton vert** d'une fenêtre → menu des dispositions (Snap Layouts).
- **Snap Assist** : après un snap, choisissez les fenêtres qui remplissent le reste.
- **Raccourcis** : <kbd>⌃</kbd><kbd>⌥</kbd> + flèches (équivalent de ⊞ + flèches),
  <kbd>⌃</kbd><kbd>⌥</kbd><kbd>Z</kbd> (équivalent de ⊞ + Z).
- Tous les réglages sont dans l'icône de la barre des menus.

Désinstallation : `make uninstall`.
