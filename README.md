# Jott

A floating plain-text scratchpad for macOS. One window, always on top, shown and hidden with a
global shortcut. You type plain text; Markdown is styled in place, with its markers left visible.

- **One window, nothing else.** No Dock icon, no menu bar icon. Option+A shows and hides it.
- **Swipe between notes.** A quick swipe is one note; a long one pages through them.
- **Markdown in place.** Headings, emphasis, lists, checkboxes, quotes, code, `//` comments.
- **AutoPaste.** While it is on, everything you copy is added to the note.
- **Themes and paper.** A theme each for light and dark mode, translucency, a grid, dots or lines.
- **Out when you need it.** Cmd+S sends the note to Apple Notes; Cmd+X takes it with you.

Everything it does is listed in [FEATURES.md](FEATURES.md).

Requires macOS 26 or later. Signing is set to "Sign to Run Locally", so no developer account is
needed.

## Install and release

With Homebrew:

    brew tap rsmike/tap
    brew trust --cask rsmike/tap/jott
    brew install --cask rsmike/tap/jott

Homebrew will not load casks from a tap that is not its own until you trust them, hence the
second line. Later, `brew upgrade --cask jott` picks up new releases. Open Jott once after
installing, and switch on "Launch at login" in its settings to keep it around.

From source, `scripts/release.sh` does the work:

| Command                                | What it does                                              |
|----------------------------------------|-----------------------------------------------------------|
| `scripts/release.sh build [version]`   | Release build and a zip of it, in `build/`.               |
| `scripts/release.sh install`           | Release build, copied to `/Applications` and launched.    |
| `scripts/release.sh publish <version>` | Unit tests, Release build, GitHub release `v<version>` with the zip, and the Homebrew cask in `rsmike/homebrew-tap` updated to match. |

`publish` wants a clean working tree that is already pushed, and needs the `gh` command signed
in. The cask it writes comes from `packaging/jott.rb.template`.

Jott is signed to run locally and is not notarized. A copy you build yourself opens normally.
A downloaded copy is quarantined by macOS, so the cask removes the quarantine flag after
installing; if you download the zip by hand, do the same with
`xattr -dr com.apple.quarantine /Applications/Jott.app`.

The first Cmd+S asks for permission to control Notes. macOS ties that permission to the app's
signature, so a locally signed build asks again after each update.

## Themes

Jott ships with a light theme (Vancouver) and a dark one (Tokyo Drift). Any `.json` file in
`~/Library/Application Support/Jott/Themes` is offered as well. Colours are `#RRGGBB` or
`#RRGGBBAA`; these are the keys Jott reads, and a file may hold others:

| Key | Used for |
|---|---|
| `name`, `isDarkTheme` | The theme's name, and whether it belongs to dark or light mode |
| `background` | The paper |
| `backgroundFade` | Behind inline code and code blocks |
| `typeMain` | Text |
| `typeLight` | Comments, markers, checked items |
| `typeHighlight` | The selection |
| `accent1Main`, `accent1Secondary`, `accent1Tertiary` | Headings of level 1, 2 and 3; the first is also the caret and a link under Cmd |
| `accent2Main`, `accent2Secondary` | Unchecked and checked checkboxes |
| `gridSuperlight`, `gridClear`, `gridBold` | The paper pattern at its three strengths; the last two are optional |

## Layout

| Path | What it is |
|---|---|
| `Core/` | Logic with no UI: notes and storage, the Markdown parser, editing rules, swipe recognition, shortcuts, themes, the Apple Notes export text. Compiled into both the app and the tests. |
| `App/` | The AppKit and SwiftUI app: window, editor, bar, settings, global shortcut, clipboard watcher. |
| `Tests/` | Unit tests for `Core/`. They run without launching the app. |
| `scripts/` | `release.sh` (build, install, publish), `make_icon.swift` (draws the app icon into `App/Assets.xcassets`) and `make_sample_notes.py` (sample data for trial runs). |
| `packaging/` | The Homebrew cask, filled in by the release script. |

The Xcode project uses file-system-synchronised folders: any file added to `App/`, `Core/` or
`Tests/` is part of the build without editing the project.

## Checking changes

```
# Unit tests for Core (does not launch the app)
xcodebuild test -project Jott.xcodeproj -scheme JottCore -derivedDataPath build/tests

# Self-test: drives the real text view (typing, Return, Tab, checkboxes, undo)
xcodebuild build -project Jott.xcodeproj -scheme Jott -configuration Debug -derivedDataPath build/app
JOTT_DATA_DIR=/tmp/jott-scratch build/app/Build/Products/Debug/Jott.app/Contents/MacOS/Jott --selftest

# Draw the window into a PNG without showing it or taking the keyboard
python3 scripts/make_sample_notes.py /tmp/jott-scratch
JOTT_DATA_DIR=/tmp/jott-scratch build/app/Build/Products/Debug/Jott.app/Contents/MacOS/Jott \
    --snapshot /tmp/jott.png --dark --bar --size 553x700
```

`JOTT_DATA_DIR` points the app at a scratch folder and a throwaway preferences domain, so trial
runs never touch real notes or settings. `--selftest` and `--snapshot` exist in Debug builds
only; `--snapshot` also takes `--light`, `--settings`, `--caret <index>`, `--scroll <points>`,
`--paper <style>`, `--strength <strength>`, `--onscreen` and `--hold <seconds>`. The PNG shows
the window's own drawing; the blur behind it and the bar's glass are not captured.

A normal launch takes the keyboard when the window appears, so do not launch the app from a
script while someone is typing. The note panel takes the keyboard whenever it is its app's key
window, even with another app active, and ordering it front is enough to make it that; captures
therefore bar it from becoming key (`NotePanel.refusesKey`). Keep that in place for any new way
of showing the window from a script.

## Data

`~/Library/Application Support/Jott/`: `notes.json`, `Backups/` (ten dated copies, one per
launch) and `Themes/` (optional extra themes).
