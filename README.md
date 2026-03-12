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
cd /Users/nbatada/git/ideas/window_organizer
swift run WindowOrganizerApp
```

## Test it
```bash
cd /Users/nbatada/git/ideas/window_organizer
swift test
```
