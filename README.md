# Window Organizer

Manual macOS menu bar app for persistent window positions.

## What it does
- Track the current app once.
- Remember manual window moves and resizes automatically.
- Restore tracked windows only when you click `Restore Tracked Windows`.
- Keep state on disk across app restarts and Mac restarts.

## What it does not do
- No keyboard shortcuts
- No automatic restore
- No tiling, snapping, or grids
- No multi-monitor support in v1

## Run it
```bash
cd /Users/nbatada/git/window_organizer_app
swift run --disable-sandbox WindowOrganizerApp
```

## Install as a real menu bar app
```bash
cd /Users/nbatada/git/window_organizer_app
chmod +x scripts/install-menu-bar-app.sh
./scripts/install-menu-bar-app.sh
```

## Notes
- The installer creates `~/Applications/WindowOrganizerApp.app`.
- The app runs as a menu bar app with no Dock icon.
- On first launch, grant Accessibility access to `WindowOrganizerApp.app` in System Settings.
- `swift test` is not available from Command Line Tools alone; use full Xcode if you want XCTest support.
```
