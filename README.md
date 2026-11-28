# Pomodoro Pet

A pet that lives on your desktop, runs a 30-minute work timer, and locks your
screen for a break with a movement task. Native Mac app (Swift + AppKit), no
dependencies.

## Install (3 steps)

1. Unzip this folder anywhere.
2. Open Terminal in the folder (in VS Code: File → Open Folder, then Terminal → New Terminal).
3. Run:

```bash
bash build-app.sh
```

That builds the app, installs it to `~/Applications/Pomodoro Pet.app`, and
launches it. You'll see the pet on screen and a paw print in your menu bar.
From then on it runs on its own — VS Code and Terminal can be closed.

To have it start every time you log in:

```bash
bash build-app.sh --login-item
```

(or add it by hand: System Settings → General → Login Items → `+`).

Requires the Xcode Command Line Tools (you already have them if `xcode-select -p` prints a path).

## Your pictures

Everything visual lives in the `Assets/` folder. Replace these files, keeping the names:

| File | What it is | Tips |
|---|---|---|
| `Assets/pet.png` | The pet | Transparent PNG, square-ish, ~400–600px. |
| `Assets/lock-background.jpg` | Lock-screen background | Any size; it's scaled to fill the screen. `.png` works too. |
| `Assets/app-icon.png` | Icon in Finder / Login Items | 1024×1024 PNG. |

The included images are placeholders. After swapping them, run `bash build-app.sh` again
(it replaces the running copy).

**Try a new image without rebuilding:** drop `pet.png` or `lock-background.jpg` into
`~/Library/Application Support/PomodoroPet/` and restart the app from the menu bar
(Quit, then reopen). Files there override the built-in ones.

**Text hard to read on your background?** Raise `lockOverlayOpacity` in
`Sources/PomodoroPet/Assets.swift` (0 = image untouched, 1 = black). The same file
has the pet's size and the fallback gradient colors.

If there's no `pet.png`, the app falls back to a drawn pet; no background image
falls back to a gradient.

## Using it

- Drag the pet anywhere (position is remembered). Double-click it for Settings.
- When the work timer ends the screen locks with a task and a countdown. Mark the
  task done and wait out the clock.
- Hold the amber button for 5 seconds to snooze a few minutes (once per break by default).
- Meeting? Paw print in the menu bar → Pause for meeting.
- Your exercises: Settings → Break task (add or remove). Duplicating a task makes
  it more likely to come up. Default starting list is in `Sources/PomodoroPet/Config.swift`.

## Where things live

```
build-app.sh                          build + install + launch (the only command you need)
Assets/                               your pictures
Sources/PomodoroPet/
  AppState.swift                      the timer and all the rules
  Assets.swift                        image loading + look-and-feel numbers
  PetWindowController.swift           the pet window (colors, ring, image drawing)
  LockWindowController.swift          lock screen (text, colors, layout)
  SettingsWindowController.swift      settings form
  StatusBarController.swift           menu bar icon + menu
  Config.swift                        saved settings and default tasks
```

## Developing

`swift build && swift run` runs it attached to the terminal (it quits when the
terminal closes). Handy for quick tests; use `build-app.sh` for the real thing.

## Honest limitation

This is friction, not a cage. Force-quitting from Activity Monitor still works,
on purpose; you should always be able to override your own computer.
