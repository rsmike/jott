# What Jott does

Jott is a floating plain-text scratchpad for macOS. This is the whole of it; anything not listed here is deliberately left out.

## Window

- One floating window: always on top, on every Space, over full-screen apps. No other window modes.
- No Dock icon and no menu bar icon. Opening Jott again from Spotlight or a launcher shows the window, in case the hotkey is ever taken by another app.
- Jott is meant to stay running, so Cmd+Q asks first. Esc cancels; a second Cmd+Q or a click on Quit quits. Logging out or restarting the Mac is not held up.
- Global hotkey, default Option+A, rebindable. It shows the window and gives it the keyboard; pressed while the window is on screen, it hides it, whether or not the window has the keyboard. Cmd+W also hides, and so does Esc while typing in the note; with the find bar open, Esc closes that first.
- The window takes the keyboard without making Jott the active app, so hiding it returns focus to the app that was in front.
- The window is the note and nothing else. The text fills it edge to edge, and fades out at the top where it scrolls under the bar's strip.
- Resizable; size and position are remembered. Dragged by its top strip.

## The bar

- One bar, at the top, hidden by default. It fades in when the pointer is over the top strip of the window and overlays the text without moving it.
- Left: note position and counts, for example `3 / 12 · 214 words · 1,302 chars`. Markdown markers, including `[x]`, are not counted as words.
- While text is selected, the counts are for the selection: `3 / 12 · 12 words · 64 chars selected`.
- On a note with nothing in it yet, the counts are replaced by `New note created`: `12 / 12 · New note created`.
- Right: AutoPaste toggle, Settings.
- It stays visible while AutoPaste is on, and flashes for about a second after switching notes.
- Short confirmations ("Note deleted · ⌘Z to undo", "Sent to Apple Notes") replace the counts for a moment.
- Its controls are round glass buttons.

## Notes

- Notes are plain text in one ordered row; no titles, folders or tags.
- Move between notes with a two-finger swipe left or right, or Cmd+[ and Cmd+]. A quick swipe moves one note; a light flick counts too. Keeping the fingers moving in a long swipe pages on through further notes, and reversing pages back.
- Swiping past the last note starts a new one; Cmd+N does the same.
- Blank notes are removed when you move away from them.
- Cmd+D deletes the current note at once, with no confirmation; Cmd+Z straight afterwards brings it back.
- Caret and scroll position are remembered per note while the app runs. The app reopens on the note you last had open.

## Writing

Text stays exactly as typed. Markers remain visible, dimmed, and the text they mark is styled in place. All text is the same size.

- `#`, `##`, `###` headings: bold, each level in its own theme colour. Deeper levels are plain text.
- `**bold**`, `*italic*`, `~~strikethrough~~`, `__underline__`, `` `inline code` ``.
- Fenced code blocks (three backticks): background wash, no styling inside, no syntax highlighting.
- A line starting with `//` is a comment: dimmed italic. Cmd+/ toggles it on the current line or selection.
- A line starting with `> ` is a quote: its text is held back a shade and wrapped lines align under it.
- A line of three or more dashes (`---`) is a divider: the dashes are dimmed and a hairline runs on to the margin.
- Checkboxes `[ ]`, `[x]`, `- [ ]`, `- [x]`: click to toggle; a checked line is dimmed and struck through.
- Typing `x` inside `[ ]` gives `[x]` straight away: the leftover space in `[x ]` or `[ x]` is removed for you.
- Bullets `- ` and numbered items `1. `: Return continues the list, Return on an empty item ends it, Tab and Shift+Tab indent by two spaces, which puts a nested item's marker under its parent's text. Wrapped lines align under the item's text.
- The dash of a plain bullet is drawn as a dot. The text still holds a dash.
- Shift+Cmd+Up and Shift+Cmd+Down move the current line, or the selected lines, up and down.
- Cmd+click on a web or mail link opens it. A link keeps its text colour and gets a faint underline; links are not shortened.
- Rows that only continue a wrapped line are indented by one character, with a small dim turn arrow in that space, which is how a soft wrap is told from a line break. List items and quotes already hang under their own text; their arrow sits in the cell just before it.
- Holding Cmd with the pointer over a link shows the pointing hand and lights that link in the theme's blue.
- Cmd+B, Cmd+I and Cmd+U wrap or unwrap the selection.
- Paste is always plain text.
- Cmd+C with nothing selected copies the whole note, and the bar confirms it.
- Cmd+X with nothing selected copies the whole note, deletes it and hides the window: write something, take it with you, and get back to the other app in one keystroke. The note can still be brought back with Cmd+Z the next time the window is shown, as long as nothing has been typed since.
- Find and replace within the note: Cmd+F, Cmd+Option+F, Cmd+G.
- Undo and redo per note.
- No autocorrect, smart quotes or text replacement.

## AutoPaste

- Turned on and off with its button in the bar.
- While on, every piece of text copied anywhere is appended to the end of the note it was started on, as plain text on its own line.
- Copies made inside Jott are ignored, and so are entries a password manager marks as concealed.
- It keeps running while the window is hidden and turns off when the app quits.

## Apple Notes

- Manual only: Cmd+S sends the current note to Apple Notes as a new note in the default folder. There is no sync and nothing is ever updated or deleted there.
- The new note is titled `Jott Note from 30.11.2026` (the day it was sent), so exports are easy to find and clean up. An empty line separates the title from the text.
- The body arrives as plain text with the Markdown markers visible.

## Look

- A theme for light mode and a theme for dark mode, following the system. Ships with Vancouver and Tokyo Drift.
- Themes are JSON files; more can be added by dropping a file into `~/Library/Application Support/Jott/Themes` (the keys are listed in the README).
- Translucent window with a blur of what is behind it, rounded corners.
- Paper: small grid, large grid, dots, ruled lines or none, at three strengths. The pattern scrolls with the text.
- The caret is the height of the text, not of the line.
- Any installed monospaced font, at one global size; Cmd+Plus and Cmd+Minus change the size.

## Settings

Eight in total, opened from the bar or with Cmd+,.

1. Global hotkey
2. Light theme
3. Dark theme
4. Font (monospaced families only)
5. Translucency
6. Paper (none, small grid, large grid, dots, lines)
7. Paper strength (subtle, clear, bold)
8. Launch at login

## Storage

- `~/Library/Application Support/Jott/notes.json`, saved automatically as you type.
- A dated copy is made at every launch; the ten newest are kept in `Backups/`.

## Not included

Sync, folders and tags, search across notes, note reordering, images, per-note fonts, calculations, timers and reminders, an in-app update checker.
