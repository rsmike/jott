import AppKit
import Combine

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = NoteStore()
    private let preferences = Preferences(defaults: Preferences.makeDefaults())
    private let barState = BarState()
    private let hotKey = GlobalHotKey()
    private let clipboard = ClipboardWatcher()

    private var model: NotesModel!
    private var noteWindow: NoteWindow!
    private var settingsWindow: SettingsWindowController?
    private var themes: [Theme] = Theme.builtIn
    /// The note AutoPaste is adding to. Nil while AutoPaste is off.
    private var autoPasteTarget: UUID?
    /// When the note on screen was last switched, to tell paging from a
    /// single step.
    private var lastNavigation: TimeInterval = 0
    private var cancellables: Set<AnyCancellable> = []
    private var appearanceObservation: NSKeyValueObservation?

    private var editor: EditorController { noteWindow.editor }

    // MARK: - Launch

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Before anything is written: a copy of the notes as they were.
        store.backUp()
        model = NotesModel(store: store)
        themes = Theme.all(userDirectory: store.themesURL)

        NSApp.mainMenu = MainMenu.build(target: self)

        let look = currentLook()
        let editor = EditorController(palette: look.palette, fonts: look.fonts)
        let bar = BarZoneView(
            state: barState,
            content: BarContent(
                model: model,
                state: barState,
                actions: BarActions(
                    toggleAutoPaste: { [weak self] in self?.toggleAutoPaste() },
                    openSettings: { [weak self] in self?.showSettings(nil) }
                )
            )
        )
        noteWindow = NoteWindow(editor: editor, barZone: bar, remembersFrame: !NoteStore.isUsingOverrideDirectory)
        noteWindow.apply(
            palette: look.palette, opacity: preferences.opacity,
            paperStyle: preferences.paperStyle, paperStrength: preferences.paperStrength, fonts: look.fonts
        )

        editor.onSelectionChange = { [weak self] stats in self?.barState.selection = stats }
        editor.onTextChange = { [weak self] text in self?.model.updateCurrentText(text) }
        editor.onSwipe = { [weak self] direction in self?.navigate(direction) }
        editor.onEscape = { [weak self] in self?.setAutoPaste(false) }
        editor.onLocalCopy = { [weak self] in self?.clipboard.ignoreCurrentContents() }
        editor.onCopyWholeNote = { [weak self] in self?.barState.show("Note copied", for: 1.6) }
        // Cutting a whole note is "done with this, take it elsewhere": the
        // text is on the clipboard, the note goes, and so does the window.
        // No confirmation in the bar, since nobody is left to read it.
        editor.onCutWholeNote = { [weak self] in
            self?.deleteCurrentNote(confirmation: nil)
            self?.hideWindow()
        }
        clipboard.onCopy = { [weak self] text in self?.addCopied(text) }
        editor.show(model.current)

        observePreferences()

        #if DEBUG
        if CommandLine.arguments.contains("--selftest") {
            // Only ever against a scratch folder, and with the editor cut
            // off from the model so nothing it types is saved.
            guard NoteStore.isUsingOverrideDirectory else {
                print("refusing to self-test without JOTT_DATA_DIR")
                exit(2)
            }
            editor.onTextChange = nil
            exit(SelfTest.run(editor: editor) ? 0 : 1)
        }
        if runSnapshotIfRequested() { return }
        #endif

        hotKey.onPress = { [weak self] in self?.toggleWindow() }
        preferences.hotKeyUnavailable = !hotKey.hold(preferences.hotKey)
        noteWindow.show()
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKey.release()
        clipboard.stop()
        model?.flush()
    }

    /// Opening Jott again (Spotlight, Raycast, Finder) shows the note. With
    /// no Dock or menu bar icon, this is the way in if the hot key is taken.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        noteWindow.show()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    // MARK: - Look

    private func currentLook() -> (palette: Palette, fonts: FontSet) {
        let isDark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let wanted = isDark ? preferences.darkThemeName : preferences.lightThemeName
        let theme = themes.first { $0.name == wanted && $0.isDarkTheme == isDark }
            ?? (isDark ? Theme.tokyoDrift : Theme.vancouver)
        return (Palette(theme), FontSet(family: preferences.fontFamily, size: CGFloat(preferences.fontSize)))
    }

    private func applyLook() {
        let look = currentLook()
        noteWindow.apply(
            palette: look.palette, opacity: preferences.opacity,
            paperStyle: preferences.paperStyle, paperStrength: preferences.paperStrength, fonts: look.fonts
        )
        editor.update(palette: look.palette, fonts: look.fonts)
    }

    private func observePreferences() {
        // @Published emits before the value is stored, so the look is
        // rebuilt on the next turn of the run loop, when it has landed.
        let lookChanges: [AnyPublisher<Void, Never>] = [
            preferences.$lightThemeName.dropFirst().map { _ in }.eraseToAnyPublisher(),
            preferences.$darkThemeName.dropFirst().map { _ in }.eraseToAnyPublisher(),
            preferences.$fontFamily.dropFirst().map { _ in }.eraseToAnyPublisher(),
            preferences.$fontSize.dropFirst().map { _ in }.eraseToAnyPublisher(),
            preferences.$opacity.dropFirst().map { _ in }.eraseToAnyPublisher(),
            preferences.$paperStyle.dropFirst().map { _ in }.eraseToAnyPublisher(),
            preferences.$paperStrength.dropFirst().map { _ in }.eraseToAnyPublisher(),
        ]
        Publishers.MergeMany(lookChanges)
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.applyLook() }
            .store(in: &cancellables)

        preferences.$hotKey
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] combo in
                guard let self, !self.preferences.isRecordingHotKey else { return }
                self.preferences.hotKeyUnavailable = !self.hotKey.hold(combo)
            }
            .store(in: &cancellables)

        // While the recorder listens the hot key is released, or the current
        // shortcut could never be pressed to record it again.
        preferences.$isRecordingHotKey
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] recording in
                guard let self else { return }
                if recording {
                    self.hotKey.release()
                } else {
                    self.preferences.hotKeyUnavailable = !self.hotKey.hold(self.preferences.hotKey)
                }
            }
            .store(in: &cancellables)

        // The system switching between light and dark picks the other theme.
        appearanceObservation = NSApp.observe(\.effectiveAppearance) { [weak self] _, _ in
            DispatchQueue.main.async { self?.applyLook() }
        }
    }

    // MARK: - Showing and hiding

    /// The hot key. A note that is on screen is hidden, whether or not it
    /// has the keyboard: it floats above everything, so when it is in the
    /// way of other work the key should simply get rid of it, and a click
    /// on it is all it takes to type in it again.
    private func toggleWindow() {
        if noteWindow.isVisible {
            hideWindow()
        } else {
            noteWindow.show()
        }
    }

    private func hideWindow() {
        model.flush()
        noteWindow.hide()
    }

    /// Cmd+Q. Jott is meant to stay running: it has no icon to relaunch it
    /// from, and because its window takes the keyboard without becoming the
    /// active app, a Cmd+Q aimed at the app behind lands here. So quitting
    /// asks first. Escape cancels; quitting takes a second Cmd+Q or a click.
    /// Return does neither, on purpose.
    ///
    /// Only this keystroke asks. Logging out, restarting or a scripted quit
    /// go through the system's own termination and are never held up.
    @objc func confirmQuit(_ sender: Any?) {
        let noteHadKeyboard = noteWindow.panel.isKeyWindow
        let wasActive = NSApp.isActive

        let alert = NSAlert()
        alert.messageText = "Quit Jott?"
        alert.informativeText = "Jott has no Dock or menu bar icon. Once it has quit, the hotkey does nothing until you open Jott again.\n\nPress ⌘Q again to quit, or Esc to keep it running."
        let quit = alert.addButton(withTitle: "Quit")
        quit.keyEquivalent = "q"
        quit.keyEquivalentModifierMask = [.command]
        alert.addButton(withTitle: "Cancel")

        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            NSApp.terminate(nil)
            return
        }
        // Back to how things were: the app that was in front is in front
        // again, and the note has the keyboard if it had it.
        if !wasActive { NSApp.deactivate() }
        if noteHadKeyboard { noteWindow.show() }
    }

    @objc func closeFrontWindow(_ sender: Any?) {
        if let settings = settingsWindow?.window, settings.isKeyWindow {
            settings.close()
        } else {
            hideWindow()
        }
    }

    @objc func showSettings(_ sender: Any?) {
        if settingsWindow == nil {
            themes = Theme.all(userDirectory: store.themesURL)
            settingsWindow = SettingsWindowController(settings: preferences, themes: themes)
        }
        settingsWindow?.show()
    }

    // MARK: - Notes

    private func navigate(_ direction: SwipeDirection) {
        let leaving = model.current.id
        let moved = direction == .next ? model.goNext() : model.goPrevious()
        guard moved else { return }
        if model.index(of: leaving) == nil { editor.forget(leaving) }
        // Paging quickly through several notes (a long swipe, a held key)
        // skips the slide, which would only smear one note into the next.
        let now = ProcessInfo.processInfo.systemUptime
        let isPaging = now - lastNavigation < 0.4
        lastNavigation = now
        showCurrentNote(transition: isPaging ? nil : direction)
    }

    private func showCurrentNote(transition: SwipeDirection? = nil) {
        editor.show(model.current, transition: transition)
        barState.flash()
    }

    @objc func nextNote(_ sender: Any?) {
        navigate(.next)
    }

    @objc func previousNote(_ sender: Any?) {
        navigate(.previous)
    }

    @objc func newNote(_ sender: Any?) {
        let leaving = model.current.id
        guard model.newNote() else { return }
        if model.index(of: leaving) == nil { editor.forget(leaving) }
        showCurrentNote(transition: .next)
    }

    @objc func deleteNote(_ sender: Any?) {
        deleteCurrentNote(confirmation: "Note deleted · ⌘Z to undo")
    }

    /// Deletes the note on screen and, given a confirmation, says so in the
    /// bar. Cmd+D and cutting a whole note both end here, so both are undone
    /// the same way.
    private func deleteCurrentNote(confirmation: String?) {
        let deleted = model.current.id
        guard model.deleteCurrent() else { return }
        editor.forget(deleted)
        if autoPasteTarget == deleted { setAutoPaste(false) }
        showCurrentNote()
        if let confirmation, model.deleteUndoArmed {
            barState.show(confirmation)
        }
    }

    /// Undo brings back a note deleted a moment ago; otherwise it undoes
    /// typing in the note on screen.
    @objc func undo(_ sender: Any?) {
        let leaving = model.current.id
        if model.restoreDeleted() {
            if model.index(of: leaving) == nil { editor.forget(leaving) }
            showCurrentNote()
            return
        }
        editor.textView.undoManager?.undo()
    }

    @objc func redo(_ sender: Any?) {
        editor.textView.undoManager?.redo()
    }

    // MARK: - Formatting

    @objc func toggleBold(_ sender: Any?) {
        editor.toggleWrap("**")
    }

    @objc func toggleItalic(_ sender: Any?) {
        editor.toggleWrap("*")
    }

    @objc func toggleUnderline(_ sender: Any?) {
        editor.toggleWrap("__")
    }

    @objc func toggleComment(_ sender: Any?) {
        editor.toggleComment()
    }

    @objc func moveLineUp(_ sender: Any?) {
        editor.moveLines(up: true)
    }

    @objc func moveLineDown(_ sender: Any?) {
        editor.moveLines(up: false)
    }

    @objc func biggerText(_ sender: Any?) {
        preferences.changeFontSize(by: 1)
    }

    @objc func smallerText(_ sender: Any?) {
        preferences.changeFontSize(by: -1)
    }

    // MARK: - AutoPaste

    private func toggleAutoPaste() {
        setAutoPaste(!barState.autoPasteOn)
    }

    private func setAutoPaste(_ on: Bool) {
        guard on != barState.autoPasteOn else { return }
        barState.autoPasteOn = on
        if on {
            autoPasteTarget = model.current.id
            clipboard.start()
        } else {
            autoPasteTarget = nil
            clipboard.stop()
        }
    }

    /// Something was copied while AutoPaste is on. It goes to the note
    /// AutoPaste was started on, whichever note is showing now.
    private func addCopied(_ text: String) {
        guard let target = autoPasteTarget else { return }
        if target == model.current.id {
            editor.appendPasted(text)
        } else if model.appendPasted(text, toNoteWithID: target) {
            editor.discardUndo(for: target)
        } else {
            // The note it was collecting into is gone.
            setAutoPaste(false)
        }
    }

    // MARK: - Apple Notes

    @objc func sendToAppleNotes(_ sender: Any?) {
        let note = model.current
        guard !note.isBlank else {
            NSSound.beep()
            return
        }
        barState.show("Sending to Apple Notes…", for: 30)
        AppleNotesSender.send(text: note.text) { [weak self] outcome in
            switch outcome {
            case .sent:
                self?.barState.show("Sent to Apple Notes")
            case .notPermitted:
                self?.barState.show("Allow Jott to control Notes in Privacy & Security › Automation", for: 6)
            case .failed(let message):
                NSLog("Jott: sending to Apple Notes failed: \(message)")
                self?.barState.show("Could not send to Apple Notes", for: 4)
            }
        }
    }

    // MARK: - Capturing the window (debug builds)

    #if DEBUG
    /// `--snapshot <png>` draws the window's contents into a PNG and quits,
    /// so the look can be checked without touching the real notes or
    /// registering the hot key. Optional: `--dark` / `--light`, `--bar`
    /// (bar visible), `--size <w>x<h>`, `--onscreen` (leave the window on
    /// screen, otherwise it is kept off it), `--hold <seconds>` (stay up).
    private func runSnapshotIfRequested() -> Bool {
        let arguments = CommandLine.arguments
        func value(after flag: String) -> String? {
            guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
            return arguments[index + 1]
        }
        guard let path = value(after: "--snapshot") else { return false }

        if let paper = value(after: "--paper").flatMap(PaperStyle.init(rawValue:)) { preferences.paperStyle = paper }
        if let strength = value(after: "--strength").flatMap(PaperStrength.init(rawValue:)) { preferences.paperStrength = strength }
        if arguments.contains("--dark") { NSApp.appearance = NSAppearance(named: .darkAqua) }
        if arguments.contains("--light") { NSApp.appearance = NSAppearance(named: .aqua) }
        applyLook()
        barState.forcedVisible = arguments.contains("--bar")

        if arguments.contains("--settings") {
            let controller = SettingsWindowController(settings: preferences, themes: themes)
            settingsWindow = controller
            if let window = controller.window {
                window.setFrameOrigin(NSPoint(x: -4000, y: -4000))
                window.orderFrontRegardless()
                capture(window, to: path, after: 1.0, hold: 0)
                return true
            }
        }

        var size = NSSize(width: 553, height: 462)
        if let text = value(after: "--size") {
            let parts = text.split(separator: "x").compactMap { Double($0) }
            if parts.count == 2 { size = NSSize(width: parts[0], height: parts[1]) }
        }
        let panel = noteWindow.panel
        let onScreen = arguments.contains("--onscreen")
        let origin = onScreen ? NSPoint(x: 120, y: 160) : NSPoint(x: -4000, y: -4000)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        // A capture must not take the keyboard away from whatever the user
        // is typing in, so the panel is barred from becoming key at all
        // (see `NotePanel.refusesKey`) before it is ordered front.
        panel.refusesKey = true
        panel.orderFrontRegardless()
        let caret = value(after: "--caret").flatMap { Int($0) } ?? 0
        editor.textView.setSelectedRange(NSRange(location: min(caret, editor.textView.textStorage?.length ?? 0), length: 0))
        let scrollY = value(after: "--scroll").flatMap { Double($0) } ?? 0
        // Scrolled once the window has laid its text out at the new size.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self else { return }
            let clip = self.editor.scrollView.contentView
            clip.scroll(to: NSPoint(x: 0, y: scrollY))
            self.editor.scrollView.reflectScrolledClipView(clip)
        }

        let hold = value(after: "--hold").flatMap { Double($0) } ?? 0
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self else { return }
            let caret = self.editor.textView.caretIndicatorHeight.map { String(format: "%.1f", $0) } ?? "no indicator view"
            print("caret height: \(caret) (text height \(String(format: "%.1f", self.editor.caretHeight)))")
        }
        capture(panel, to: path, after: 1.0, hold: hold)
        return true
    }

    private func capture(_ window: NSWindow, to path: String, after delay: TimeInterval, hold: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            guard let view = window.contentView,
                  let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)
            else {
                print("snapshot failed: no content view")
                NSApp.terminate(nil)
                return
            }
            view.cacheDisplay(in: view.bounds, to: bitmap)
            do {
                try bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
                print("snapshot written: \(path)")
            } catch {
                print("snapshot failed: \(error.localizedDescription)")
            }
            fflush(stdout)
            DispatchQueue.main.asyncAfter(deadline: .now() + hold) {
                NSApp.terminate(nil)
            }
        }
    }
    #endif
}
