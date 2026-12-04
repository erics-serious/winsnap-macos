# Contributing to WinSnap

Thanks for your interest! Issues and pull requests are welcome.

## Getting started

```bash
git clone https://github.com/erics-serious/winsnap-macos.git
```

```bash
cd winsnap-macos && make test && make run
```

`make run` launches the debug build from the terminal (logs appear there). The
terminal app you launch it from needs the Accessibility permission, or build the
bundle with `make app` and open `build/WinSnap.app`.

Read [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) first: it explains the
coordinate spaces and the event flow.

## Guidelines

- **Logic goes in `WinSnapCore`** (pure Swift, no AppKit) and gets unit tests.
  The `WinSnap` target should mostly glue AppKit / Accessibility to that logic.
- **Mimic Windows 11.** When in doubt about a behaviour, do what Windows does.
- **Stay light.** No dependencies, no polling, no Accessibility call per mouse event.
- **No new permissions.** Accessibility must remain the only one.
- **Comment the why**, not the what. Every type has a short doc comment.
- Swift API Design Guidelines, 4-space indentation, lines ≤ 120 characters.

## Before opening a pull request

```bash
make test
```

```bash
make app
```

Then try the change on a real Mac (ideally with two displays) and describe what
you tested in the pull request. CI builds and tests every push on macOS.

## Releasing

Bump `CFBundleShortVersionString` / `CFBundleVersion` in `Resources/Info.plist`,
then push a tag `vX.Y.Z`: the CI publishes `WinSnap.zip` as a GitHub release.
