import AppKit

/// A scroll view that turns a horizontal two-finger swipe, a horizontal
/// wheel burst, or a mouse's back/forward buttons into "switch note".
final class SwipeScrollView: NSScrollView {
    var onSwipe: ((SwipeDirection) -> Void)?

    private var recognizer = SwipeRecognizer()

    /// Always the overlay scroller. With a mouse attached, or "Show scroll
    /// bars: Always", the system would switch to the legacy scroller, which
    /// takes a strip off the text column and draws an opaque track down the
    /// side of the translucent note.
    override var scrollerStyle: NSScroller.Style {
        get { .overlay }
        set { super.scrollerStyle = .overlay }
    }

    override func scrollWheel(with event: NSEvent) {
        switch recognizer.judge(ScrollInput(event)) {
        case .turn(let direction):
            onSwipe?(direction)
        case .swallow:
            break
        case .scroll:
            super.scrollWheel(with: event)
        }
    }

    override func otherMouseDown(with event: NSEvent) {
        switch event.buttonNumber {
        case 3: onSwipe?(.previous)
        case 4: onSwipe?(.next)
        default: super.otherMouseDown(with: event)
        }
    }
}

/// Holds the scroll view and fades its top edge out, so text scrolling up
/// under the bar's strip dissolves instead of being cut off at the window's
/// edge. Only the text fades; the paper behind it is a separate view.
final class FadingContainerView: NSView {
    /// How far down from the top edge the text is back to full strength.
    static let fadeHeight: CGFloat = 38

    private let fade = CAGradientLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        let clear = NSColor.black.withAlphaComponent(0).cgColor
        let opaque = NSColor.black.cgColor
        fade.colors = [clear, clear, opaque, opaque]
        // Unit coordinates of a layer run bottom to top.
        fade.startPoint = CGPoint(x: 0.5, y: 1)
        fade.endPoint = CGPoint(x: 0.5, y: 0)
        layer?.mask = fade
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func layout() {
        super.layout()
        let height = max(bounds.height, 1)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fade.frame = bounds
        fade.locations = [0, NSNumber(value: 4 / height), NSNumber(value: Self.fadeHeight / height), 1]
        CATransaction.commit()
    }
}

/// The note's text view. Everything it adds to `NSTextView` is routed to the
/// `EditorController`, which knows the note's structure.
final class JottTextView: NSTextView {
    weak var editor: EditorController?

    override func insertNewline(_ sender: Any?) {
        if let edit = editor?.newlineEdit() {
            apply(edit)
        } else {
            super.insertNewline(sender)
        }
    }

    override func insertTab(_ sender: Any?) {
        if let edit = editor?.indentEdit(outdent: false) {
            apply(edit)
        } else {
            super.insertTab(sender)
        }
    }

    override func insertBacktab(_ sender: Any?) {
        if let edit = editor?.indentEdit(outdent: true) {
            apply(edit)
        }
    }

    /// Escape puts away whatever is in front. NSTextView would otherwise
    /// open the completion list.
    override func cancelOperation(_ sender: Any?) {
        // While an input method is composing, Escape is its to deal with.
        guard !hasMarkedText() else { return }
        editor?.escape()
    }

    override func mouseDown(with event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if event.clickCount == 1,
           let index = characterIndex(under: convert(event.locationInWindow, from: nil)) {
            if modifiers.isEmpty, editor?.toggleCheckbox(at: index) == true { return }
            if modifiers == [.command], editor?.openLink(at: index) == true { return }
        }
        super.mouseDown(with: event)
    }

    // MARK: Caret

    // Lines are taller than the text, and the caret would fill the whole
    // line. AppKit draws the caret with an indicator view it adds to the
    // text view and resizes as the caret moves; each time it does, the
    // indicator is brought back to text height, centred where the glyphs sit.

    private var isTrimmingCaret = false

    override func didAddSubview(_ subview: NSView) {
        super.didAddSubview(subview)
        guard let indicator = subview as? NSTextInsertionIndicator else { return }
        indicator.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(
            self, selector: #selector(caretFrameDidChange(_:)),
            name: NSView.frameDidChangeNotification, object: indicator
        )
        trimCaret(indicator)
    }

    override func willRemoveSubview(_ subview: NSView) {
        if subview is NSTextInsertionIndicator {
            NotificationCenter.default.removeObserver(self, name: NSView.frameDidChangeNotification, object: subview)
        }
        super.willRemoveSubview(subview)
    }

    @objc private func caretFrameDidChange(_ notification: Notification) {
        guard let indicator = notification.object as? NSView else { return }
        trimCaret(indicator)
    }

    private func trimCaret(_ indicator: NSView) {
        guard !isTrimmingCaret, let height = editor?.caretHeight, indicator.frame.height > height + 1 else { return }
        isTrimmingCaret = true
        var frame = indicator.frame
        frame.origin.y += (frame.height - height) / 2
        frame.size.height = height
        indicator.frame = frame
        isTrimmingCaret = false
    }

    /// The caret indicator's current height, for the self-test.
    var caretIndicatorHeight: CGFloat? {
        subviews.first { $0 is NSTextInsertionIndicator }?.frame.height
    }

    // MARK: Pointer

    // The bar lies over the top strip of the text. NSTextView sets the
    // I-beam itself whenever the pointer moves over its visible area, bar
    // or no bar, so over that strip it is told to show the arrow instead.

    private func isUnderBar(_ windowPoint: NSPoint) -> Bool {
        guard let height = window?.contentView?.bounds.height else { return false }
        return windowPoint.y >= height - BarZoneView.height
    }

    private var hoverTrackingArea: NSTrackingArea?

    /// NSTextView's own tracking only serves its I-beam, so the view asks
    /// for pointer movement itself.
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverTrackingArea { removeTrackingArea(hoverTrackingArea) }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        hoverTrackingArea = area
    }

    override func mouseMoved(with event: NSEvent) {
        if isUnderBar(event.locationInWindow) {
            editor?.setLinkHover(at: nil)
            NSCursor.arrow.set()
        } else if !updateLinkHover(windowPoint: event.locationInWindow, modifiers: event.modifierFlags) {
            super.mouseMoved(with: event)
        }
    }

    override func cursorUpdate(with event: NSEvent) {
        if isUnderBar(event.locationInWindow) {
            NSCursor.arrow.set()
        } else if editor?.hasLinkHover == true {
            NSCursor.pointingHand.set()
        } else {
            super.cursorUpdate(with: event)
        }
    }

    /// Pressing or releasing Cmd with the pointer already resting on a link
    /// lights or dims it at once, without waiting for the pointer to move.
    override func flagsChanged(with event: NSEvent) {
        super.flagsChanged(with: event)
        guard let window else { return }
        let point = window.mouseLocationOutsideOfEventStream
        guard visibleRect.contains(convert(point, from: nil)), !isUnderBar(point) else {
            editor?.setLinkHover(at: nil)
            return
        }
        let wasLit = editor?.hasLinkHover == true
        if !updateLinkHover(windowPoint: point, modifiers: event.modifierFlags), wasLit {
            NSCursor.iBeam.set()
        }
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        editor?.setLinkHover(at: nil)
    }

    /// With Cmd held (and nothing else) over a link: lights the link and
    /// shows the pointing hand. Anything else clears it. Returns whether a
    /// link is lit.
    private func updateLinkHover(windowPoint: NSPoint, modifiers: NSEvent.ModifierFlags) -> Bool {
        let held = modifiers.intersection([.command, .option, .control, .shift])
        guard held == [.command],
              let index = characterIndex(under: convert(windowPoint, from: nil)),
              editor?.setLinkHover(at: index) == true
        else {
            editor?.setLinkHover(at: nil)
            return false
        }
        NSCursor.pointingHand.set()
        return true
    }

    override func resetCursorRects() {
        var textArea = visibleRect
        textArea.origin.y += BarZoneView.height
        textArea.size.height = max(0, textArea.height - BarZoneView.height)
        addCursorRect(textArea, cursor: .iBeam)
    }

    /// The character whose glyph is under `point`, or nil in empty space.
    func characterIndex(under point: NSPoint) -> Int? {
        guard let layoutManager, let textContainer, let textStorage, textStorage.length > 0 else { return nil }
        let origin = textContainerOrigin
        let local = NSPoint(x: point.x - origin.x, y: point.y - origin.y)
        let glyph = layoutManager.glyphIndex(for: local, in: textContainer)
        guard glyph < layoutManager.numberOfGlyphs else { return nil }
        let rect = layoutManager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: textContainer)
        guard rect.insetBy(dx: -2, dy: 0).contains(local) else { return nil }
        return layoutManager.characterIndexForGlyph(at: glyph)
    }

    /// Where Copy writes. The general clipboard, except in the self-test,
    /// which must not touch the real one.
    var pasteboard: NSPasteboard = .general

    /// With nothing selected, Copy takes the whole note.
    override func copy(_ sender: Any?) {
        if selectedRange().length == 0 {
            guard !string.isEmpty else { return }
            pasteboard.clearContents()
            pasteboard.setString(string, forType: .string)
            editor?.onLocalCopy?()
            editor?.onCopyWholeNote?()
            return
        }
        super.copy(sender)
        editor?.onLocalCopy?()
    }

    /// NSTextView offers Copy and Cut only while there is a selection; here
    /// they also work on a bare caret, as long as the note has any text.
    override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(copy(_:)) || item.action == #selector(cut(_:)), selectedRange().length == 0 {
            return !string.isEmpty
        }
        return super.validateUserInterfaceItem(item)
    }

    /// With nothing selected, Cut takes the whole note: its text goes to
    /// the clipboard and the note itself is deleted (by the app, the same
    /// way Cmd+D deletes, so Cmd+Z brings it back).
    override func cut(_ sender: Any?) {
        if selectedRange().length == 0 {
            guard !string.isEmpty else { return }
            pasteboard.clearContents()
            pasteboard.setString(string, forType: .string)
            editor?.onLocalCopy?()
            editor?.onCutWholeNote?()
            return
        }
        super.cut(sender)
        editor?.onLocalCopy?()
    }

    override func didChangeText() {
        super.didChangeText()
        editor?.textViewDidChangeText()
    }

    override func draw(_ dirtyRect: NSRect) {
        editor?.drawDecorations(in: dirtyRect)
        super.draw(dirtyRect)
    }

    /// Makes one edit through the undo-aware path, then places the selection.
    func apply(_ edit: TextEdit) {
        guard let textStorage, NSMaxRange(edit.range) <= textStorage.length,
              shouldChangeText(in: edit.range, replacementString: edit.replacement)
        else { return }
        textStorage.replaceCharacters(in: edit.range, with: edit.replacement)
        didChangeText()
        let length = textStorage.length
        let location = min(edit.selection.location, length)
        setSelectedRange(NSRange(location: location, length: min(edit.selection.length, length - location)))
    }
}

/// Owns the text view: shows a note, styles its Markdown in place, and
/// answers the keys and clicks that depend on the note's structure.
final class EditorController: NSObject, NSTextViewDelegate, NSTextStorageDelegate {
    /// The side margins. The text container adds 5 points of its own.
    static let horizontalInset: CGFloat = 28
    static let verticalInset: CGFloat = 46

    /// What goes in the window: the scroll view inside its fading wrapper.
    let view = FadingContainerView(frame: .zero)
    let scrollView = SwipeScrollView()
    let textView: JottTextView

    /// The note's text after every edit made in the text view.
    var onTextChange: ((String) -> Void)?
    var onSwipe: ((SwipeDirection) -> Void)?
    /// Escape was pressed with nothing nearer to put away.
    var onEscape: (() -> Void)?
    /// The text view just wrote to the clipboard.
    var onLocalCopy: (() -> Void)?
    /// Copy was used with nothing selected and took the whole note.
    var onCopyWholeNote: (() -> Void)?
    /// Cut was used with nothing selected: the note's text is on the
    /// clipboard and the note is to be deleted.
    var onCutWholeNote: (() -> Void)?
    /// Counts for the selected text, or nil when nothing is selected.
    var onSelectionChange: ((TextStats?) -> Void)?
    /// Where Cmd+click sends a link. Replaced in the self-test, so a test
    /// run never opens a browser.
    var openURL: (URL) -> Void = { NSWorkspace.shared.open($0) }

    private(set) var noteID: UUID?
    private var palette: Palette
    private var fonts: FontSet
    private var lines: [Markup.Line] = []
    private var codeRanges: [(range: NSRange, isBlock: Bool)] = []
    /// Where the dashes of plain `- ` bullets are; each is drawn as a dot.
    private var bulletLocations: [Int] = []
    /// The `---` lines; each gets a hairline running on to the margin.
    private var ruleRanges: [NSRange] = []
    private var reportedSelection: TextStats?
    /// The link lit because Cmd is held over it.
    private var hoveredLink: NSRange?
    private var paragraphStyles: [Int: NSParagraphStyle] = [:]
    private var viewStates: [UUID: ViewState] = [:]
    private var undoManagers: [UUID: UndoManager] = [:]
    private var isLoading = false
    private var isNormalizing = false

    private struct ViewState {
        var selection: NSRange
        var scrollY: CGFloat
    }

    init(palette: Palette, fonts: FontSet) {
        self.palette = palette
        self.fonts = fonts
        textView = JottTextView(usingTextLayoutManager: false)
        super.init()
        configure()
    }

    private func configure() {
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.automaticallyAdjustsContentInsets = false
        // The top strip of the window belongs to the bar, so the find bar
        // goes at the bottom.
        scrollView.findBarPosition = .belowContent
        scrollView.onSwipe = { [weak self] direction in self?.onSwipe?(direction) }

        textView.editor = self
        textView.delegate = self
        textView.textStorage?.delegate = self

        // The note is plain text, kept exactly as typed: every automatic
        // substitution and correction is off.
        textView.isRichText = false
        textView.importsGraphics = false
        textView.usesFontPanel = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isAutomaticDataDetectionEnabled = false
        textView.isAutomaticTextCompletionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isGrammarCheckingEnabled = false
        textView.smartInsertDeleteEnabled = false

        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: Self.horizontalInset, height: Self.verticalInset)
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true

        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)

        scrollView.documentView = textView
        scrollView.frame = view.bounds
        scrollView.autoresizingMask = [.width, .height]
        view.addSubview(scrollView)
        applyLook()
    }

    /// The height the caret is drawn at: the text's own, not the line's.
    var caretHeight: CGFloat { fonts.naturalLineHeight + 2 }

    // MARK: - Look

    func update(palette: Palette, fonts: FontSet) {
        guard palette != self.palette || fonts != self.fonts else { return }
        self.palette = palette
        self.fonts = fonts
        applyLook()
    }

    private func applyLook() {
        paragraphStyles.removeAll()
        textView.insertionPointColor = palette.caret
        textView.selectedTextAttributes = [.backgroundColor: palette.selection]
        textView.defaultParagraphStyle = paragraphStyle(hang: Self.wrapIndentColumns)
        textView.typingAttributes = baseAttributes(hang: Self.wrapIndentColumns)
        restyleAll()
    }

    /// `hang` is how many columns the line's continued rows are indented.
    private func paragraphStyle(hang: Int) -> NSParagraphStyle {
        if let cached = paragraphStyles[hang] { return cached }
        let style = NSMutableParagraphStyle()
        style.minimumLineHeight = fonts.lineHeight
        style.maximumLineHeight = fonts.lineHeight
        style.headIndent = CGFloat(hang) * fonts.charWidth
        style.defaultTabInterval = CGFloat(Markup.tabColumns) * fonts.charWidth
        style.tabStops = []
        style.lineBreakMode = .byWordWrapping
        paragraphStyles[hang] = style
        return style
    }

    private func baseAttributes(hang: Int) -> [NSAttributedString.Key: Any] {
        [
            .font: fonts.regular,
            .foregroundColor: palette.text,
            .paragraphStyle: paragraphStyle(hang: hang),
            .baselineOffset: fonts.baselineOffset,
        ]
    }

    // MARK: - Showing a note

    /// Puts `note` in the text view. Switching notes remembers where the
    /// previous one was left and restores where this one was; a note seen
    /// for the first time opens with the caret at its end.
    func show(_ note: Note, transition: SwipeDirection? = nil) {
        if let current = noteID, current != note.id {
            viewStates[current] = ViewState(
                selection: textView.selectedRange(),
                scrollY: scrollView.contentView.bounds.origin.y
            )
        }
        textView.breakUndoCoalescing()
        if let transition, textView.window?.isVisible == true,
           !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            addTransition(transition)
        }

        noteID = note.id
        setLinkHover(at: nil)
        isLoading = true
        textView.string = note.text
        isLoading = false

        let length = textView.textStorage?.length ?? 0
        if let layoutManager = textView.layoutManager, let container = textView.textContainer {
            layoutManager.ensureLayout(for: container)
        }
        textView.sizeToFit()

        if let state = viewStates[note.id] {
            let location = min(state.selection.location, length)
            textView.setSelectedRange(NSRange(location: location, length: min(state.selection.length, length - location)))
            let clip = scrollView.contentView
            let maxY = max(0, textView.frame.height - clip.bounds.height)
            clip.scroll(to: NSPoint(x: 0, y: min(max(state.scrollY, 0), maxY)))
            scrollView.reflectScrolledClipView(clip)
        } else {
            textView.setSelectedRange(NSRange(location: length, length: 0))
            textView.scrollRangeToVisible(NSRange(location: length, length: 0))
        }
    }

    /// The text slides in from the side it was swiped from; the paper under
    /// it stays put.
    private func addTransition(_ direction: SwipeDirection) {
        scrollView.wantsLayer = true
        let transition = CATransition()
        transition.type = .push
        transition.subtype = direction == .next ? .fromRight : .fromLeft
        transition.duration = 0.18
        transition.timingFunction = CAMediaTimingFunction(name: .easeOut)
        scrollView.layer?.add(transition, forKey: "noteSwitch")
    }

    func focus() {
        textView.window?.makeFirstResponder(textView)
    }

    /// Drops everything remembered about a note that no longer exists.
    func forget(_ id: UUID) {
        undoManagers[id] = nil
        viewStates[id] = nil
    }

    /// A note's text was changed behind the text view's back, so the undo
    /// steps recorded against its old text no longer apply.
    func discardUndo(for id: UUID) {
        undoManagers[id]?.removeAllActions()
    }

    // MARK: - Commands

    func toggleWrap(_ marker: String) {
        guard let storage = textView.textStorage else { return }
        let selection = textView.selectedRange()
        guard !isInCodeBlock(selection.location),
              let edit = Editing.toggleWrap(marker, in: storage.mutableString, selection: selection)
        else {
            NSSound.beep()
            return
        }
        textView.breakUndoCoalescing()
        textView.apply(edit)
    }

    func moveLines(up: Bool) {
        guard let storage = textView.textStorage,
              let edit = Editing.moveLines(in: storage.mutableString, selection: textView.selectedRange(), up: up)
        else {
            NSSound.beep()
            return
        }
        textView.breakUndoCoalescing()
        textView.apply(edit)
        textView.scrollRangeToVisible(textView.selectedRange())
    }

    /// Cmd+click: opens the link under the click, if there is one.
    func openLink(at index: Int) -> Bool {
        guard let storage = textView.textStorage,
              let url = Links.url(at: index, in: storage.mutableString)
        else { return false }
        // The browser coming forward means the Cmd release never reaches
        // this window, so the link is dimmed now.
        setLinkHover(at: nil)
        openURL(url)
        return true
    }

    var hasLinkHover: Bool { hoveredLink != nil }

    /// Lights the link under `index` in the theme's blue, or with nil (or
    /// where there is no link) puts everything back. The colour is laid
    /// over the text for display only: the note's own styling and its undo
    /// history are not touched. Returns whether a link is now lit.
    @discardableResult
    func setLinkHover(at index: Int?) -> Bool {
        var target: NSRange?
        if let index, let text = textView.textStorage?.mutableString {
            target = Links.link(at: index, in: text)?.range
        }
        guard target != hoveredLink else { return target != nil }
        hoveredLink = target
        guard let layoutManager = textView.layoutManager, let length = textView.textStorage?.length else {
            return target != nil
        }
        let whole = NSRange(location: 0, length: length)
        for key in [NSAttributedString.Key.foregroundColor, .underlineStyle, .underlineColor] {
            layoutManager.removeTemporaryAttribute(key, forCharacterRange: whole)
        }
        if let target, NSMaxRange(target) <= length {
            layoutManager.addTemporaryAttributes(
                [
                    .foregroundColor: palette.link,
                    .underlineStyle: NSUnderlineStyle.single.rawValue,
                    .underlineColor: palette.link,
                ],
                forCharacterRange: target
            )
        }
        return target != nil
    }

    func toggleComment() {
        guard let storage = textView.textStorage,
              let edit = Editing.toggleComment(in: storage.mutableString, selection: textView.selectedRange())
        else { return }
        textView.breakUndoCoalescing()
        textView.apply(edit)
    }

    /// Escape closes the find bar if it is open; otherwise it is for the
    /// window to act on.
    func escape() {
        if scrollView.isFindBarVisible {
            let hide = NSMenuItem()
            hide.tag = NSTextFinder.Action.hideFindInterface.rawValue
            textView.performTextFinderAction(hide)
        } else {
            onEscape?()
        }
    }

    /// AutoPaste adding a copied item to the note on screen. Goes through
    /// the text view so it can be undone like typing.
    func appendPasted(_ item: String) {
        guard let storage = textView.textStorage else { return }
        guard let addition = NotesModel.addition(for: item, to: textView.string) else { return }
        let end = storage.length
        var selection = textView.selectedRange()
        let caretWasAtEnd = selection.length == 0 && selection.location == end
        if caretWasAtEnd {
            selection = NSRange(location: end + (addition as NSString).length, length: 0)
        }
        textView.breakUndoCoalescing()
        textView.apply(TextEdit(range: NSRange(location: end, length: 0), replacement: addition, selection: selection))
        if caretWasAtEnd {
            textView.scrollRangeToVisible(textView.selectedRange())
        }
    }

    // MARK: - Keys and clicks (called by the text view)

    func newlineEdit() -> TextEdit? {
        guard let storage = textView.textStorage else { return nil }
        let selection = textView.selectedRange()
        guard !isInCodeBlock(selection.location) else { return nil }
        return Editing.newline(in: storage.mutableString, selection: selection)
    }

    func indentEdit(outdent: Bool) -> TextEdit? {
        guard let storage = textView.textStorage else { return nil }
        let selection = textView.selectedRange()
        guard !isInCodeBlock(selection.location) else { return nil }
        return Editing.indent(in: storage.mutableString, selection: selection, outdent: outdent)
    }

    func toggleCheckbox(at index: Int) -> Bool {
        guard let storage = textView.textStorage, !isInCodeBlock(index),
              let toggle = Editing.checkboxToggle(in: storage.mutableString, at: index)
        else { return false }
        var selection = textView.selectedRange()
        let delta = (toggle.replacement as NSString).length - toggle.range.length
        if selection.location >= NSMaxRange(toggle.range) { selection.location += delta }
        textView.breakUndoCoalescing()
        textView.apply(TextEdit(range: toggle.range, replacement: toggle.replacement, selection: selection))
        return true
    }

    /// After every edit: `[x ]` and `[ x]` under the caret become `[x]`.
    /// Skipped during undo and redo, or undo could never get back past it.
    func textViewDidChangeText() {
        setLinkHover(at: nil)
        guard !isLoading, !isNormalizing, let storage = textView.textStorage else { return }
        if let manager = textView.undoManager, manager.isUndoing || manager.isRedoing { return }
        let selection = textView.selectedRange()
        guard selection.length == 0, !isInCodeBlock(selection.location),
              let edit = Editing.normalizedCheckbox(in: storage.mutableString, caret: selection.location)
        else { return }
        isNormalizing = true
        textView.apply(edit)
        isNormalizing = false
    }

    private func isInCodeBlock(_ location: Int) -> Bool {
        for line in lines where location >= line.range.location && location <= NSMaxRange(line.range) {
            return line.inCodeBlock
        }
        return false
    }

    // MARK: - NSTextViewDelegate

    func textDidChange(_ notification: Notification) {
        guard !isLoading else { return }
        onTextChange?(textView.string)
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        reportSelection()
    }

    private func reportSelection() {
        var stats: TextStats?
        let ranges = textView.selectedRanges.map(\.rangeValue).filter { $0.length > 0 }
        if !ranges.isEmpty, let text = textView.textStorage?.mutableString {
            let selected = ranges
                .filter { NSMaxRange($0) <= text.length }
                .map { text.substring(with: $0) }
                .joined(separator: "\n")
            stats = TextStats.of(selected)
        }
        // Moving a bare caret reports nothing new; only changes are passed on.
        guard stats != reportedSelection else { return }
        reportedSelection = stats
        onSelectionChange?(stats)
    }

    /// Each note keeps its own undo history, so switching notes and coming
    /// back does not lose it, and one note's steps never replay into another.
    func undoManager(for view: NSTextView) -> UndoManager? {
        guard let noteID else { return nil }
        if let existing = undoManagers[noteID] { return existing }
        let manager = UndoManager()
        undoManagers[noteID] = manager
        return manager
    }

    // MARK: - Styling

    /// Styling happens after the edit has been processed, not before.
    /// Attribute changes made in `willProcessEditing` widen the range the
    /// text view is told was edited, and it then moves the caret to the end
    /// of that range: typing mid-line would throw the caret to the end of
    /// the line (or of the note, below a code fence) on every keystroke.
    func textStorage(
        _ textStorage: NSTextStorage,
        didProcessEditing editedMask: NSTextStorageEditActions,
        range editedRange: NSRange,
        changeInLength delta: Int
    ) {
        guard editedMask.contains(.editedCharacters) else { return }
        let text = textStorage.mutableString
        let hadFence = Markup.containsFence(lines)
        lines = Markup.parse(text)

        let location = min(editedRange.location, text.length)
        let length = min(editedRange.length, text.length - location)
        var dirty = text.lineRange(for: NSRange(location: location, length: length))
        // A fence changes how every line after it reads.
        if hadFence || Markup.containsFence(lines) {
            dirty.length = text.length - dirty.location
        }
        style(textStorage, in: dirty)
        refreshDecorations()
        textView.needsDisplay = true
    }

    private func restyleAll() {
        guard let storage = textView.textStorage else { return }
        lines = Markup.parse(storage.mutableString)
        storage.beginEditing()
        style(storage, in: NSRange(location: 0, length: storage.length))
        storage.endEditing()
        refreshDecorations()
        textView.needsDisplay = true
    }

    /// Restyles every line that touches `dirty`. Attributes only: the
    /// characters are never changed here.
    private func style(_ storage: NSTextStorage, in dirty: NSRange) {
        let length = storage.length
        guard length > 0 else { return }
        let dirtyEnd = NSMaxRange(dirty)
        // The links Cmd+click would open, found once for the whole stretch
        // being restyled and handed out to its lines in order.
        let links = Links.ranges(in: storage.mutableString, range: NSIntersectionRange(dirty, NSRange(location: 0, length: length)))
        var nextLink = 0

        for (index, line) in lines.enumerated() {
            let start = line.range.location
            let nextStart = index + 1 < lines.count ? lines[index + 1].range.location : length
            if nextStart <= dirty.location { continue }
            if start >= dirtyEnd { break }
            let full = NSRange(location: start, length: min(nextStart, length) - start)
            guard full.length > 0 else { continue }

            storage.setAttributes(baseAttributes(hang: wrapColumns(for: line)), range: full)
            if line.range.length > 0 {
                applySpans(of: line, to: storage)
            }
            while nextLink < links.count, NSMaxRange(links[nextLink]) <= start { nextLink += 1 }
            var link = nextLink
            while link < links.count, links[link].location < NSMaxRange(line.range) {
                // Text in a code block is shown as typed, links included.
                if !line.inCodeBlock {
                    storage.addAttributes(linkUnderline, range: NSIntersectionRange(links[link], line.range))
                }
                link += 1
            }
            // Setting the note font puts every character on it, including
            // ones it has no glyph for (emoji, symbols, other scripts). The
            // storage's own substitution pass has already run by now, so it
            // is run again over what was just restyled.
            storage.fixFontAttribute(in: full)
        }
    }

    private func applySpans(of line: Markup.Line, to storage: NSTextStorage) {
        let lineStart = line.range.location
        let count = line.range.length
        // Bold and italic can overlap (a bold word in a heading, italic in
        // bold), so the traits are collected per character and the fonts
        // set afterwards in runs.
        var traits = [UInt8](repeating: 0, count: count)
        func mark(_ range: NSRange, _ bit: UInt8) {
            let lower = max(range.location - lineStart, 0)
            let upper = min(NSMaxRange(range) - lineStart, count)
            guard lower < upper else { return }
            for i in lower..<upper { traits[i] |= bit }
        }
        let boldBit: UInt8 = 1
        let italicBit: UInt8 = 2
        var checkedBodies: [NSRange] = []

        for span in line.spans {
            switch span.kind {
            case .heading(let level):
                mark(span.range, boldBit)
                storage.addAttribute(.foregroundColor, value: palette.heading(level), range: span.range)
            case .headingMarker(let level):
                storage.addAttribute(
                    .foregroundColor,
                    value: palette.heading(level).withAlphaComponent(0.5),
                    range: span.range
                )
            case .bold:
                mark(span.range, boldBit)
            case .italic:
                mark(span.range, italicBit)
            case .strike:
                storage.addAttributes(struckThrough, range: span.range)
            case .underline:
                storage.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: span.range)
            case .code:
                break
            case .listMarker:
                // A plain bullet's dash is hidden; a dot is drawn in its
                // place (see `drawDecorations`). The dash is still there to
                // select, copy and delete.
                let color = isPlainBullet(span, in: line, text: storage.mutableString) ? NSColor.clear : palette.dim
                storage.addAttribute(.foregroundColor, value: color, range: span.range)
            case .quote:
                storage.addAttribute(.foregroundColor, value: palette.quote, range: span.range)
            case .marker, .fence, .rule:
                storage.addAttribute(.foregroundColor, value: palette.dim, range: span.range)
            case .comment:
                mark(span.range, italicBit)
                storage.addAttribute(.foregroundColor, value: palette.dim, range: span.range)
            case .checkbox(let checked):
                storage.addAttribute(
                    .foregroundColor,
                    value: checked ? palette.checkedCheckbox : palette.checkbox,
                    range: span.range
                )
            case .checkedText:
                checkedBodies.append(span.range)
            }
        }
        // Last, so a checked item is dimmed and struck through whatever
        // else is inside it.
        for body in checkedBodies {
            storage.addAttributes(struckThrough, range: body)
        }

        var i = 0
        while i < count {
            let value = traits[i]
            var j = i + 1
            while j < count, traits[j] == value { j += 1 }
            if value != 0 {
                storage.addAttributes(
                    fonts.attributes(bold: value & boldBit != 0, italic: value & italicBit != 0),
                    range: NSRange(location: lineStart + i, length: j - i)
                )
            }
            i = j
        }
    }

    /// A link keeps its text colour; a faint underline is all that says
    /// Cmd+click will open it.
    private var linkUnderline: [NSAttributedString.Key: Any] {
        [
            .underlineStyle: NSUnderlineStyle.single.rawValue,
            .underlineColor: palette.dim.withAlphaComponent(0.7),
        ]
    }

    private var struckThrough: [NSAttributedString.Key: Any] {
        [
            .strikethroughStyle: NSUnderlineStyle.single.rawValue,
            .strikethroughColor: palette.dim,
            .foregroundColor: palette.dim,
        ]
    }

    // MARK: - Decorations drawn under the text

    /// The dash of a `- ` item that has no checkbox after it.
    private func isPlainBullet(_ span: Markup.Span, in line: Markup.Line, text: NSString) -> Bool {
        guard span.kind == .listMarker, span.range.length == 1, span.range.location < text.length,
              text.character(at: span.range.location) == Unit.dash
        else { return false }
        return !line.spans.contains { span in
            if case .checkbox = span.kind { return true }
            return false
        }
    }

    private func refreshDecorations() {
        var ranges: [(range: NSRange, isBlock: Bool)] = []
        var bullets: [Int] = []
        var rules: [NSRange] = []
        let text: NSString = textView.textStorage?.mutableString ?? ""
        var blockStart: Int?
        var blockEnd = 0
        for line in lines {
            if line.inCodeBlock {
                if blockStart == nil { blockStart = line.range.location }
                blockEnd = NSMaxRange(line.range)
            } else {
                if let start = blockStart {
                    ranges.append((NSRange(location: start, length: blockEnd - start), true))
                    blockStart = nil
                }
                for span in line.spans {
                    switch span.kind {
                    case .code:
                        ranges.append((span.range, false))
                    case .rule:
                        rules.append(span.range)
                    case .listMarker where isPlainBullet(span, in: line, text: text):
                        bullets.append(span.range.location)
                    default:
                        break
                    }
                }
            }
        }
        if let start = blockStart {
            ranges.append((NSRange(location: start, length: blockEnd - start), true))
        }
        codeRanges = ranges
        bulletLocations = bullets
        ruleRanges = rules
    }

    /// Everything drawn under the glyphs: code washes, wrap arrows, bullet
    /// dots, and the hairlines of dividers.
    func drawDecorations(in dirtyRect: NSRect) {
        drawCodeBackgrounds(in: dirtyRect)
        drawWrapMarks(in: dirtyRect)
        drawBulletsAndRules(in: dirtyRect)
    }

    /// How far the continued rows of an ordinary line are indented, in
    /// characters. List items and quotes already hang under their own text.
    static let wrapIndentColumns = 1

    /// The columns a line's continued rows are indented by.
    private func wrapColumns(for line: Markup.Line) -> Int {
        line.hang > 0 ? line.hang : Self.wrapIndentColumns
    }

    /// A small turn arrow at the start of every row that only continues a
    /// wrapped line, drawn in the last character cell of that row's
    /// indentation, right before its text. Together with the indentation it
    /// is what tells a soft wrap from a real line break.
    private func drawWrapMarks(in dirtyRect: NSRect) {
        guard let layoutManager = textView.layoutManager,
              let container = textView.textContainer,
              let length = textView.textStorage?.length, length > 0
        else { return }

        let origin = textView.textContainerOrigin
        let textLeft = origin.x + container.lineFragmentPadding
        let visibleGlyphs = layoutManager.glyphRange(
            forBoundingRect: dirtyRect.offsetBy(dx: -origin.x, dy: -origin.y),
            in: container
        )
        let visible = layoutManager.characterRange(forGlyphRange: visibleGlyphs, actualGlyphRange: nil)
        // The arrow's shaft runs along the middle of the row's lowercase
        // letters, and the whole mark is sized to one character cell.
        let midText = fonts.baselineFromLineTop - fonts.xHeight / 2
        let cell = fonts.charWidth
        let head = cell * 0.22
        palette.dim.withAlphaComponent(0.6).setStroke()

        for line in lines {
            if NSMaxRange(line.range) < visible.location { continue }
            if line.range.location > NSMaxRange(visible) { break }
            guard line.range.length > 0, NSMaxRange(line.range) <= length else { continue }
            let glyphs = layoutManager.glyphRange(forCharacterRange: line.range, actualCharacterRange: nil)
            guard glyphs.length > 0 else { continue }
            let cellLeft = textLeft + CGFloat(wrapColumns(for: line) - 1) * cell
            var isFirstRow = true
            layoutManager.enumerateLineFragments(forGlyphRange: glyphs) { rect, _, _, _, _ in
                defer { isFirstRow = false }
                guard !isFirstRow else { return }
                let y = rect.minY + origin.y + midText
                guard y + head + 1 >= dirtyRect.minY, y - cell * 0.4 - 1 <= dirtyRect.maxY else { return }
                // Down from the row above, then across towards the text.
                let left = cellLeft + cell * 0.2
                let right = cellLeft + cell * 0.82
                let arrow = NSBezierPath()
                arrow.lineWidth = 1
                arrow.lineCapStyle = .round
                arrow.lineJoinStyle = .round
                arrow.move(to: NSPoint(x: left, y: y - cell * 0.38))
                arrow.line(to: NSPoint(x: left, y: y))
                arrow.line(to: NSPoint(x: right, y: y))
                arrow.move(to: NSPoint(x: right - head, y: y - head))
                arrow.line(to: NSPoint(x: right, y: y))
                arrow.line(to: NSPoint(x: right - head, y: y + head))
                arrow.stroke()
            }
        }
    }

    private func drawBulletsAndRules(in dirtyRect: NSRect) {
        guard !bulletLocations.isEmpty || !ruleRanges.isEmpty,
              let layoutManager = textView.layoutManager,
              let container = textView.textContainer,
              let length = textView.textStorage?.length, length > 0
        else { return }

        let origin = textView.textContainerOrigin
        let visibleGlyphs = layoutManager.glyphRange(
            forBoundingRect: dirtyRect.offsetBy(dx: -origin.x, dy: -origin.y),
            in: container
        )
        let visible = layoutManager.characterRange(forGlyphRange: visibleGlyphs, actualGlyphRange: nil)
        // The middle of a lowercase letter, measured down from the line's top.
        let midText = fonts.baselineFromLineTop - fonts.xHeight / 2
        let scale = textView.window?.backingScaleFactor ?? 2

        palette.text.setFill()
        let radius = max(1.5, fonts.charWidth * 0.2)
        for location in bulletLocations where location < length && NSLocationInRange(location, visible) {
            let glyph = layoutManager.glyphIndexForCharacter(at: location)
            let rect = layoutManager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container)
                .offsetBy(dx: origin.x, dy: origin.y)
            let dot = NSRect(x: rect.midX - radius, y: rect.minY + midText - radius, width: radius * 2, height: radius * 2)
            if dot.intersects(dirtyRect) {
                NSBezierPath(ovalIn: dot).fill()
            }
        }

        palette.dim.withAlphaComponent(0.55).setFill()
        let right = origin.x + container.size.width - container.lineFragmentPadding
        for range in ruleRanges where range.length > 0 && NSMaxRange(range) <= length
            && range.location <= NSMaxRange(visible) && NSMaxRange(range) >= visible.location {
            let glyphs = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            guard glyphs.length > 0 else { continue }
            let rect = layoutManager.boundingRect(forGlyphRange: glyphs, in: container)
                .offsetBy(dx: origin.x, dy: origin.y)
            let left = rect.maxX + fonts.charWidth * 0.6
            guard right - left > fonts.charWidth else { continue }
            let y = ((rect.minY + midText) * scale).rounded() / scale
            NSRect(x: left, y: y, width: right - left, height: 1 / scale).fill(using: .sourceOver)
        }
    }

    /// The wash behind inline code and code blocks. A block gets one rounded
    /// panel across the column; inline code gets a pill at text height
    /// rather than the full height of its line.
    private func drawCodeBackgrounds(in dirtyRect: NSRect) {
        guard !codeRanges.isEmpty,
              let layoutManager = textView.layoutManager,
              let container = textView.textContainer,
              let length = textView.textStorage?.length, length > 0
        else { return }

        let origin = textView.textContainerOrigin
        let visibleGlyphs = layoutManager.glyphRange(
            forBoundingRect: dirtyRect.offsetBy(dx: -origin.x, dy: -origin.y),
            in: container
        )
        let visible = layoutManager.characterRange(forGlyphRange: visibleGlyphs, actualGlyphRange: nil)
        palette.codeBackground.setFill()

        for (range, isBlock) in codeRanges {
            guard range.length > 0, NSMaxRange(range) <= length,
                  range.location <= NSMaxRange(visible), NSMaxRange(range) >= visible.location
            else { continue }
            let glyphs = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            guard glyphs.length > 0 else { continue }

            if isBlock {
                var union = NSRect.null
                layoutManager.enumerateLineFragments(forGlyphRange: glyphs) { rect, _, _, _, _ in
                    union = union.union(rect)
                }
                guard !union.isNull else { continue }
                // The panel starts at the text column and runs a little
                // past the column on the right.
                var box = union.offsetBy(dx: origin.x, dy: origin.y)
                box.origin.x += 1
                box.size.width += 7
                if box.intersects(dirtyRect) {
                    NSBezierPath(roundedRect: box, xRadius: 7, yRadius: 7).fill()
                }
            } else {
                let noSelection = NSRange(location: NSNotFound, length: 0)
                let naturalHeight = fonts.naturalLineHeight
                layoutManager.enumerateEnclosingRects(
                    forGlyphRange: glyphs,
                    withinSelectedGlyphRange: noSelection,
                    in: container
                ) { rect, _ in
                    var box = rect.offsetBy(dx: origin.x, dy: origin.y)
                    let trim = max(0, (box.height - naturalHeight) / 2 - 1)
                    box = box.insetBy(dx: -1, dy: trim)
                    if box.intersects(dirtyRect) {
                        NSBezierPath(roundedRect: box, xRadius: 4, yRadius: 4).fill()
                    }
                }
            }
        }
    }
}
