#if DEBUG
import AppKit

/// `--selftest`: drives the real text view the way the keyboard and mouse
/// would and checks what the note's text becomes. This covers the wiring
/// between the text view and the editing rules, which the unit tests (pure
/// logic only) cannot reach. Run against a scratch folder:
///
///     JOTT_DATA_DIR=/tmp/jott-scratch Jott.app/Contents/MacOS/Jott --selftest
enum SelfTest {
    static func run(editor: EditorController) -> Bool {
        let view = editor.textView
        var failures = 0

        func load(_ text: String, caret: Int? = nil) {
            editor.show(Note(text: text))
            let length = (text as NSString).length
            view.setSelectedRange(NSRange(location: caret ?? length, length: 0))
        }
        func type(_ text: String) {
            view.insertText(text, replacementRange: view.selectedRange())
        }
        func check(_ name: String, _ condition: Bool, _ detail: @autoclosure () -> String = "") {
            if condition {
                print("ok    \(name)")
            } else {
                failures += 1
                print("FAIL  \(name) \(detail())")
            }
        }
        func expectText(_ name: String, _ expected: String) {
            check(name, view.string == expected, "got \(view.string.debugDescription), expected \(expected.debugDescription)")
        }
        func attributes(at index: Int) -> [NSAttributedString.Key: Any] {
            view.textStorage?.attributes(at: index, effectiveRange: nil) ?? [:]
        }
        func isBold(at index: Int) -> Bool {
            guard let font = attributes(at: index)[.font] as? NSFont else { return false }
            return font.fontDescriptor.symbolicTraits.contains(.bold) || attributes(at: index)[.strokeWidth] != nil
        }
        func isItalic(at index: Int) -> Bool {
            guard let font = attributes(at: index)[.font] as? NSFont else { return false }
            return font.fontDescriptor.symbolicTraits.contains(.italic) || attributes(at: index)[.obliqueness] != nil
        }
        func color(at index: Int) -> NSColor? {
            attributes(at: index)[.foregroundColor] as? NSColor
        }

        // Typing and Return in a list.
        load("")
        type("- one")
        view.insertNewline(nil)
        expectText("Return continues a bullet", "- one\n- ")
        type("two")
        view.insertNewline(nil)
        view.insertNewline(nil)
        expectText("Return on an empty bullet ends the list", "- one\n- two\n")

        load("1. first")
        view.insertNewline(nil)
        expectText("Return continues a numbered list", "1. first\n2. ")

        load("- [x] done")
        view.insertNewline(nil)
        expectText("Return after a checked item starts an unchecked one", "- [x] done\n- [ ] ")

        load("plain text")
        view.insertNewline(nil)
        expectText("Return on an ordinary line is a line break", "plain text\n")

        // Tab.
        load("- item")
        view.insertTab(nil)
        expectText("Tab indents a list item by two spaces", "  - item")
        view.insertBacktab(nil)
        expectText("Shift-Tab outdents it", "- item")
        load("plain")
        view.insertTab(nil)
        expectText("Tab on an ordinary line inserts a tab", "plain\t")

        // Checkboxes.
        load("- [ ] task", caret: 3)
        type("x")
        expectText("Typing x before the space in [ ] checks the box", "- [x] task")
        check("Caret lands after the x", view.selectedRange() == NSRange(location: 4, length: 0), "got \(view.selectedRange())")

        load("- [ ] task", caret: 4)
        type("x")
        expectText("Typing x after the space in [ ] checks the box", "- [x] task")
        check("Caret lands after the x (second case)", view.selectedRange() == NSRange(location: 4, length: 0), "got \(view.selectedRange())")

        load("[ ] bare", caret: 1)
        type("X")
        expectText("A bare checkbox normalises too", "[X] bare")

        load("see [ ] here", caret: 5)
        type("x")
        expectText("A bracket pair mid-line is left alone", "see [x ] here")

        load("- [ ] task")
        check("Clicking a checkbox toggles it", editor.toggleCheckbox(at: 3))
        expectText("Checkbox is now checked", "- [x] task")
        check("Clicking again unchecks", editor.toggleCheckbox(at: 2))
        expectText("Checkbox is unchecked again", "- [ ] task")
        check("A click on the item's text is not a toggle", !editor.toggleCheckbox(at: 8))

        // Undo.
        load("- [ ] task", caret: 3)
        type("x")
        view.undoManager?.undo()
        expectText("Undo takes back the typed x and the tidy-up", "- [ ] task")

        // Formatting commands.
        load("some word here")
        view.setSelectedRange(NSRange(location: 5, length: 4))
        editor.toggleWrap("**")
        expectText("Cmd+B wraps the selection", "some **word** here")
        check("Bold text is bold", isBold(at: 8))
        check("Text outside is not bold", !isBold(at: 1))
        editor.toggleWrap("**")
        expectText("Cmd+B again unwraps", "some word here")

        load("note line")
        editor.toggleComment()
        expectText("Cmd+/ comments the line", "// note line")
        check("A comment is italic", isItalic(at: 4))
        editor.toggleComment()
        expectText("Cmd+/ again uncomments", "note line")

        // Styling.
        load("# Title\nbody *it* text\n- [x] done\n```\n**not bold**\n```\nafter **bold**")
        let text = view.string as NSString
        check("A heading is bold", isBold(at: 3))
        check("Heading and body differ in colour", color(at: 3) != color(at: 9))
        check("Italic span is italic", isItalic(at: text.range(of: "*it*").location + 1))
        check("Body text is upright", !isItalic(at: 9))
        let done = text.range(of: "done").location
        check("A checked item is struck through", attributes(at: done)[.strikethroughStyle] != nil)
        check("Markers inside a code block are not styled", !isBold(at: text.range(of: "not bold").location))
        check("Styling resumes after the block", isBold(at: text.range(of: "bold", options: .backwards).location))

        // Editing a fence restyles what follows.
        load("```\n**x**")
        check("Text after an open fence is code", !isBold(at: 6))
        view.setSelectedRange(NSRange(location: 0, length: 3))
        view.deleteBackward(nil)
        check("Removing the fence brings the styling back", view.string.contains("**x**") && isBold(at: (view.string as NSString).range(of: "x").location),
              "text \(view.string.debugDescription)")

        // The caret stays where the typing is.
        load("# Title\nsome text here\n```\ncode\n```\nmore", caret: 12)
        type("X")
        check("Typing mid-line leaves the caret after the typed character",
              view.selectedRange() == NSRange(location: 13, length: 0), "got \(view.selectedRange())")
        type("Y")
        expectText("The next character follows it", "# Title\nsomeXY text here\n```\ncode\n```\nmore")
        load("emoji 🙂 and ✓ symbols")
        check("Characters the note font lacks still get a font that has them",
              (attributes(at: 6)[.font] as? NSFont)?.fontName != (attributes(at: 0)[.font] as? NSFont)?.fontName)

        // Moving lines.
        load("one\ntwo\nthree", caret: 5)
        editor.moveLines(up: true)
        expectText("Shift+Cmd+Up moves the line up", "two\none\nthree")
        check("The caret travels with the line", view.selectedRange() == NSRange(location: 1, length: 0), "got \(view.selectedRange())")
        editor.moveLines(up: false)
        editor.moveLines(up: false)
        expectText("Shift+Cmd+Down twice moves it to the bottom", "one\nthree\ntwo")
        view.undoManager?.undo()
        expectText("One undo takes back one move", "one\ntwo\nthree")

        // Quotes, dividers, bullets.
        load("> quoted\n---\n- bullet\n- [ ] task\nplain")
        let styled = view.string as NSString
        check("Quoted text is set apart from body text",
              color(at: styled.range(of: "quoted").location) != color(at: styled.range(of: "plain").location))
        check("A divider's dashes are dimmed", color(at: styled.range(of: "---").location) != color(at: styled.range(of: "plain").location))
        check("A plain bullet's dash is hidden for the drawn dot",
              color(at: styled.range(of: "- bullet").location) == NSColor.clear)
        check("A checkbox item keeps its dash",
              color(at: styled.range(of: "- [ ]").location) != NSColor.clear)

        // Links.
        var opened: [URL] = []
        editor.openURL = { opened.append($0) }
        load("see https://example.com/page for more")
        check("Cmd+click on a link opens it", editor.openLink(at: 8) && opened.map(\.absoluteString) == ["https://example.com/page"],
              "opened \(opened)")
        check("Cmd+click elsewhere is not a link", !editor.openLink(at: 1) && opened.count == 1)

        check("A link is underlined", attributes(at: 8)[.underlineStyle] != nil)
        check("Text around it is not", attributes(at: 1)[.underlineStyle] == nil)
        view.setSelectedRange(NSRange(location: 4, length: 20))
        type("plain")
        check("The underline goes when the link does", attributes(at: 5)[.underlineStyle] == nil, view.string)
        load("```\nhttps://example.com\n```\nafter https://example.com")
        check("A link inside a code block is left as typed", attributes(at: 6)[.underlineStyle] == nil)
        check("A link after the block is underlined", attributes(at: (view.string as NSString).length - 5)[.underlineStyle] != nil)

        // Cmd held over a link.
        load("see https://example.com/page for more")
        func lit(_ index: Int) -> Bool {
            view.layoutManager?.temporaryAttributes(atCharacterIndex: index, effectiveRange: nil)[.foregroundColor] != nil
        }
        check("Cmd over a link lights it", editor.setLinkHover(at: 10) && lit(10) && editor.hasLinkHover)
        check("Only the link is lit", !lit(1) && !lit(30))
        check("Moving off the link dims it", !editor.setLinkHover(at: 1) && !lit(10) && !editor.hasLinkHover)
        editor.setLinkHover(at: 10)
        type("x")
        check("Typing dims a lit link", !editor.hasLinkHover && !lit(10))
        editor.setLinkHover(at: 10)
        _ = editor.openLink(at: 10)
        check("Opening a link dims it", !editor.hasLinkHover)

        // Selection counts.
        var reported: [TextStats?] = []
        editor.onSelectionChange = { reported.append($0) }
        load("one two three four")
        view.setSelectedRange(NSRange(location: 4, length: 9))
        check("Selecting text reports its counts", reported.last == .some(TextStats(words: 2, characters: 9)), "got \(reported)")
        view.setSelectedRange(NSRange(location: 2, length: 0))
        check("Clearing the selection reports none", reported.last == .some(nil), "got \(reported)")
        let reports = reported.count
        view.setSelectedRange(NSRange(location: 3, length: 0))
        check("Moving a bare caret reports nothing new", reported.count == reports)
        editor.onSelectionChange = nil

        // The caret is text height, not line height.
        if let caret = view.caretIndicatorHeight {
            check("The caret is trimmed to text height", caret <= editor.caretHeight + 0.5, "caret \(caret), wanted \(editor.caretHeight)")
        } else {
            print("note  no caret indicator view exists in this run, so its height was not checked")
        }

        // Copy with nothing selected takes the whole note. A private
        // clipboard stands in for the real one.
        let clipboard = NSPasteboard.withUniqueName()
        view.pasteboard = clipboard
        var wholeNoteCopies = 0
        editor.onCopyWholeNote = { wholeNoteCopies += 1 }
        let copyItem = NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        load("first line\nsecond line", caret: 3)
        check("Copy is offered with nothing selected", view.validateUserInterfaceItem(copyItem))
        view.copy(nil)
        check("Copy with nothing selected copies the whole note",
              clipboard.string(forType: .string) == "first line\nsecond line" && wholeNoteCopies == 1,
              "got \(clipboard.string(forType: .string) ?? "nil")")
        load("")
        check("Copy is not offered on an empty note", !view.validateUserInterfaceItem(copyItem))
        view.copy(nil)
        check("Copy on an empty note leaves the clipboard alone", clipboard.string(forType: .string) == "first line\nsecond line")

        // Cut with nothing selected hands the whole note over for deletion.
        var wholeNoteCuts = 0
        editor.onCutWholeNote = { wholeNoteCuts += 1 }
        let cutItem = NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        load("cut me\nwhole", caret: 2)
        check("Cut is offered with nothing selected", view.validateUserInterfaceItem(cutItem))
        view.cut(nil)
        check("Cut with nothing selected copies the whole note and asks for it to be deleted",
              clipboard.string(forType: .string) == "cut me\nwhole" && wholeNoteCuts == 1,
              "got \(clipboard.string(forType: .string) ?? "nil"), \(wholeNoteCuts) cuts")
        expectText("The text view leaves the note's text for the app to remove", "cut me\nwhole")
        // Cut and Copy with a selection are AppKit's own and write to the
        // real clipboard, so they are deliberately not exercised here.
        load("")
        check("Cut is not offered on an empty note", !view.validateUserInterfaceItem(cutItem))
        view.cut(nil)
        check("Cut on an empty note does nothing", wholeNoteCuts == 1 && clipboard.string(forType: .string) == "cut me\nwhole")
        editor.onCutWholeNote = nil

        view.pasteboard = .general
        editor.onCopyWholeNote = nil
        clipboard.releaseGlobally()

        // Each note keeps its own undo history.
        let first = Note(text: "alpha")
        let second = Note(text: "beta")
        editor.show(first)
        type(" one")
        editor.show(second)
        type(" two")
        editor.show(Note(id: first.id, text: view.string == "beta two" ? "alpha one" : "?"))
        view.undoManager?.undo()
        expectText("Undo after switching back acts on that note only", "alpha")

        // AutoPaste into the note on screen.
        load("start")
        editor.appendPasted("copied text")
        editor.appendPasted("second\n")
        expectText("AutoPaste adds each copy on its own line", "start\ncopied text\nsecond\n")

        // Escape: the find bar goes first, then the window.
        let panel = view.window as? NotePanel
        let couldTakeKeys = panel?.refusesKey
        panel?.refusesKey = true
        let onEscape = editor.onEscape
        var escapes = 0
        editor.onEscape = { escapes += 1 }
        load("find me")
        view.cancelOperation(nil)
        check("Escape with nothing else open is passed on to hide the window", escapes == 1, "got \(escapes)")
        let showFind = NSMenuItem()
        showFind.tag = NSTextFinder.Action.showFindInterface.rawValue
        view.performTextFinderAction(showFind)
        check("Cmd+F opens the find bar", editor.scrollView.isFindBarVisible)
        view.cancelOperation(nil)
        check("Escape with the find bar open closes it and nothing else", !editor.scrollView.isFindBarVisible && escapes == 1, "visible \(editor.scrollView.isFindBarVisible), escapes \(escapes)")
        view.cancelOperation(nil)
        check("Escape again is passed on", escapes == 2, "got \(escapes)")
        view.setMarkedText("´", selectedRange: NSRange(location: 1, length: 0), replacementRange: view.selectedRange())
        view.cancelOperation(nil)
        check("Escape while an input method is composing is left alone", escapes == 2, "got \(escapes)")
        view.unmarkText()
        editor.onEscape = onEscape
        if let couldTakeKeys { panel?.refusesKey = couldTakeKeys }

        print(failures == 0 ? "SELFTEST PASSED" : "SELFTEST FAILED (\(failures))")
        return failures == 0
    }
}
#endif
