import Foundation

/// One change to the text: replace `range` with `replacement`, then select
/// `selection`. Always applied as a single edit, so it is one undo step.
struct TextEdit: Equatable {
    var range: NSRange
    var replacement: String
    var selection: NSRange
}

/// What the keyboard does beyond inserting characters. Pure functions over
/// the text and the selection, so every rule is covered by tests.
enum Editing {
    /// One level of nesting: two spaces, which lines a nested item's marker
    /// up with its parent's text.
    static let indentUnit = "  "

    /// The line holding `location`, without its terminator.
    static func lineRange(in text: NSString, at location: Int) -> NSRange {
        let clamped = min(max(location, 0), text.length)
        var start = 0
        var end = 0
        var contentsEnd = 0
        text.getLineStart(&start, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: clamped, length: 0))
        return NSRange(location: start, length: contentsEnd - start)
    }

    // MARK: - Return

    /// Return at the end of a list item continues the list with the same
    /// marker (the next number for a numbered item, an unchecked box for a
    /// checkbox). Return on an item with no text ends the list by clearing
    /// the line. Nil means an ordinary line break.
    static func newline(in text: NSString, selection: NSRange) -> TextEdit? {
        guard selection.length == 0 else { return nil }
        let line = lineRange(in: text, at: selection.location)
        guard selection.location == NSMaxRange(line),
              let item = ListItem.parse(text, line: line)
        else { return nil }

        let body = text.substring(with: NSRange(location: item.bodyStart, length: NSMaxRange(line) - item.bodyStart))
        if body.trimmingCharacters(in: .whitespaces).isEmpty {
            return TextEdit(range: line, replacement: "", selection: NSRange(location: line.location, length: 0))
        }

        var next = "\n" + item.indent
        if let bullet = item.bullet {
            next += bullet + " "
        } else if let number = item.number {
            next += "\(number + 1). "
        }
        if item.checkbox != nil { next += "[ ] " }
        let caret = selection.location + (next as NSString).length
        return TextEdit(range: selection, replacement: next, selection: NSRange(location: caret, length: 0))
    }

    // MARK: - Tab

    /// Tab and Shift+Tab on list items move them one level (two spaces) in
    /// or out. Nil
    /// when no selected line is a list item (Tab then inserts a tab), or
    /// when nothing would change.
    static func indent(in text: NSString, selection: NSRange, outdent: Bool) -> TextEdit? {
        let block = text.lineRange(for: selection)
        guard block.length > 0 else { return nil }

        let result = NSMutableString()
        var caret = selection.location
        var touchedAny = false
        var location = block.location
        while location < NSMaxRange(block) {
            var start = 0
            var end = 0
            var contentsEnd = 0
            text.getLineStart(&start, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: location, length: 0))
            let content = NSRange(location: start, length: contentsEnd - start)
            var line = text.substring(with: NSRange(location: start, length: end - start))

            if ListItem.parse(text, line: content) != nil {
                var delta = 0
                if outdent {
                    // One level out: an indent unit, or a tab, or a single
                    // odd space left over from some other indentation.
                    if line.hasPrefix(indentUnit) {
                        delta = -indentUnit.count
                    } else if line.hasPrefix("\t") || line.hasPrefix(" ") {
                        delta = -1
                    }
                    line.removeFirst(-delta)
                } else {
                    delta = indentUnit.count
                    line = indentUnit + line
                }
                if delta != 0 {
                    touchedAny = true
                    if selection.location >= start, selection.location <= contentsEnd {
                        caret = max(start, selection.location + delta)
                    }
                }
            }
            result.append(line)
            location = end
        }
        guard touchedAny else { return nil }

        let replacement = result as String
        let newSelection: NSRange
        if selection.length == 0 {
            newSelection = NSRange(location: caret, length: 0)
        } else {
            // NSString's literal suffix test: to Swift, "\r\n" is one
            // character that does not end in "\n".
            var length = result.length
            if result.hasSuffix("\r\n") {
                length -= 2
            } else if length > 0, Unit.isLineBreak(result.character(at: length - 1)) {
                length -= 1
            }
            newSelection = NSRange(location: block.location, length: length)
        }
        return TextEdit(range: block, replacement: replacement, selection: newSelection)
    }

    // MARK: - Moving lines

    /// Moves the line holding the caret, or every line the selection
    /// touches, one line up or down by swapping it with its neighbour. The
    /// selection travels with the text. Nil at the top or bottom of the
    /// note, where there is nowhere to go.
    static func moveLines(in text: NSString, selection: NSRange, up: Bool) -> TextEdit? {
        guard NSMaxRange(selection) <= text.length else { return nil }
        func line(at location: Int) -> (start: Int, contentsEnd: Int, end: Int) {
            var start = 0
            var end = 0
            var contentsEnd = 0
            text.getLineStart(&start, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: location, length: 0))
            return (start, contentsEnd, end)
        }
        func substring(_ from: Int, _ to: Int) -> String {
            text.substring(with: NSRange(location: from, length: to - from))
        }

        var start = 0
        var end = 0
        var contentsEnd = 0
        text.getLineStart(&start, end: &end, contentsEnd: &contentsEnd, for: selection)
        let block = substring(start, contentsEnd)
        let blockBreak = substring(contentsEnd, end)

        if up {
            guard start > 0 else { return nil }
            let previous = line(at: start - 1)
            let previousText = substring(previous.start, previous.contentsEnd)
            let previousBreak = substring(previous.contentsEnd, previous.end)
            // The last line of a note has no line break of its own; the two
            // lines trade places and the break stays between them.
            let replacement = blockBreak.isEmpty
                ? block + previousBreak + previousText
                : block + blockBreak + previousText + previousBreak
            return TextEdit(
                range: NSRange(location: previous.start, length: end - previous.start),
                replacement: replacement,
                selection: NSRange(location: selection.location - (start - previous.start), length: selection.length)
            )
        }

        guard !blockBreak.isEmpty else { return nil }
        let next = line(at: end)
        let nextText = substring(next.start, next.contentsEnd)
        let nextBreak = substring(next.contentsEnd, next.end)
        let replacement = nextBreak.isEmpty
            ? nextText + blockBreak + block
            : nextText + nextBreak + block + blockBreak
        let shift = (nextText as NSString).length + ((nextBreak.isEmpty ? blockBreak : nextBreak) as NSString).length
        return TextEdit(
            range: NSRange(location: start, length: next.end - start),
            replacement: replacement,
            selection: NSRange(location: selection.location + shift, length: selection.length)
        )
    }

    // MARK: - Checkboxes

    /// The replacement that flips the checkbox under `location`, or nil when
    /// `location` is not on a checkbox's brackets.
    static func checkboxToggle(in text: NSString, at location: Int) -> (range: NSRange, replacement: String)? {
        let line = lineRange(in: text, at: location)
        guard let item = ListItem.parse(text, line: line),
              let box = item.checkbox,
              location >= box.location, location < NSMaxRange(box)
        else { return nil }
        return (box, item.isChecked ? "[ ]" : "[x]")
    }

    /// Typing `x` inside `[ ]` leaves `[x ]` or `[ x]`. This is the edit that
    /// drops the leftover space, so checking a box by hand is one keystroke.
    /// Only acts on a checkbox at the start of a line (after indentation and
    /// an optional `-` or `•`) and only while the caret is on it.
    static func normalizedCheckbox(in text: NSString, caret: Int) -> TextEdit? {
        let line = lineRange(in: text, at: caret)
        let end = NSMaxRange(line)
        var i = line.location
        while i < end, Unit.isBlank(text.character(at: i)) { i += 1 }
        if i + 1 < end, text.character(at: i) == Unit.dash || text.character(at: i) == Unit.bullet,
           Unit.isBlank(text.character(at: i + 1)) {
            i += 1
            while i < end, Unit.isBlank(text.character(at: i)) { i += 1 }
        }
        guard i + 3 < end,
              text.character(at: i) == Unit.leftBracket,
              text.character(at: i + 3) == Unit.rightBracket,
              caret >= i, caret <= i + 4
        else { return nil }

        let first = text.character(at: i + 1)
        let second = text.character(at: i + 2)
        let drop: Int
        if first == Unit.space, Unit.isX(second) {
            drop = i + 1
        } else if Unit.isX(first), second == Unit.space {
            drop = i + 2
        } else {
            return nil
        }
        let newCaret = caret > drop ? caret - 1 : caret
        return TextEdit(
            range: NSRange(location: drop, length: 1),
            replacement: "",
            selection: NSRange(location: newCaret, length: 0)
        )
    }

    // MARK: - Comments

    /// Cmd+/: adds `// ` to every non-blank selected line, or removes it when
    /// they all have it already. On an empty line it starts a comment.
    static func toggleComment(in text: NSString, selection: NSRange) -> TextEdit? {
        struct LineInfo {
            var start: Int
            var contentStart: Int
            var contentsEnd: Int
            var end: Int
        }
        let block = text.lineRange(for: selection)
        var infos: [LineInfo] = []
        var location = block.location
        repeat {
            var start = 0
            var end = 0
            var contentsEnd = 0
            text.getLineStart(&start, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: location, length: 0))
            var contentStart = start
            while contentStart < contentsEnd, Unit.isBlank(text.character(at: contentStart)) { contentStart += 1 }
            infos.append(LineInfo(start: start, contentStart: contentStart, contentsEnd: contentsEnd, end: end))
            location = end
        } while location < NSMaxRange(block)

        func isComment(_ info: LineInfo) -> Bool {
            info.contentStart + 1 < info.contentsEnd
                && text.character(at: info.contentStart) == Unit.slash
                && text.character(at: info.contentStart + 1) == Unit.slash
        }

        let nonBlank = infos.filter { $0.contentStart < $0.contentsEnd }
        let targets = nonBlank.isEmpty ? infos : nonBlank
        let removing = !nonBlank.isEmpty && nonBlank.allSatisfy(isComment)

        let whole = NSRange(location: infos[0].start, length: infos[infos.count - 1].end - infos[0].start)
        let result = NSMutableString(string: text.substring(with: whole))
        var selectionStart = selection.location
        var selectionEnd = NSMaxRange(selection)

        for info in targets.reversed() {
            let relative = info.contentStart - whole.location
            if removing {
                var length = 2
                if info.contentStart + 2 < info.contentsEnd, text.character(at: info.contentStart + 2) == Unit.space {
                    length = 3
                }
                result.deleteCharacters(in: NSRange(location: relative, length: length))
                if selectionStart > info.contentStart { selectionStart = max(info.contentStart, selectionStart - length) }
                if selectionEnd > info.contentStart { selectionEnd = max(info.contentStart, selectionEnd - length) }
            } else {
                result.insert("// ", at: relative)
                if selectionStart >= info.contentStart { selectionStart += 3 }
                if selectionEnd >= info.contentStart { selectionEnd += 3 }
            }
        }

        return TextEdit(
            range: whole,
            replacement: result as String,
            selection: NSRange(location: selectionStart, length: max(0, selectionEnd - selectionStart))
        )
    }

    // MARK: - Bold, italic, underline

    /// Cmd+B, Cmd+I, Cmd+U: wraps the selection in `marker`, or takes the
    /// markers off a selection that already has them (whether or not the
    /// markers are part of the selection). With nothing selected it inserts
    /// an empty pair with the caret between, and pressed again there removes
    /// it. Nil for a selection that spans lines, which a pair cannot mark.
    static func toggleWrap(_ marker: String, in text: NSString, selection: NSRange) -> TextEdit? {
        let length = (marker as NSString).length
        guard length > 0, NSMaxRange(selection) <= text.length else { return nil }

        func substring(_ location: Int, _ count: Int) -> String? {
            guard location >= 0, location + count <= text.length else { return nil }
            return text.substring(with: NSRange(location: location, length: count))
        }

        // A single `*` only means italic when it is not half of a `**` bold
        // marker: a run of one star is italic, a run of three is bold and
        // italic together, a run of two is bold alone.
        let isSingleStar = marker == "*"
        func starsBefore(_ location: Int) -> Int {
            var count = 0
            while location - count - 1 >= 0, text.character(at: location - count - 1) == Unit.star { count += 1 }
            return count
        }
        func starsAfter(_ location: Int) -> Int {
            var count = 0
            while location + count < text.length, text.character(at: location + count) == Unit.star { count += 1 }
            return count
        }
        func isItalicRun(_ count: Int) -> Bool { count == 1 || count == 3 }

        if selection.length == 0 {
            let caret = selection.location
            if substring(caret - length, length) == marker, substring(caret, length) == marker,
               !isSingleStar || (isItalicRun(starsBefore(caret)) && isItalicRun(starsAfter(caret))) {
                return TextEdit(
                    range: NSRange(location: caret - length, length: length * 2),
                    replacement: "",
                    selection: NSRange(location: caret - length, length: 0)
                )
            }
            return TextEdit(
                range: selection,
                replacement: marker + marker,
                selection: NSRange(location: caret + length, length: 0)
            )
        }

        let selected = text.substring(with: selection)
        guard !selected.contains(where: \.isNewline) else { return nil }

        if substring(selection.location - length, length) == marker,
           substring(NSMaxRange(selection), length) == marker,
           !isSingleStar || (isItalicRun(starsBefore(selection.location)) && isItalicRun(starsAfter(NSMaxRange(selection)))) {
            return TextEdit(
                range: NSRange(location: selection.location - length, length: selection.length + length * 2),
                replacement: selected,
                selection: NSRange(location: selection.location - length, length: selection.length)
            )
        }

        let selectedNS = selected as NSString
        let inner = selectedNS.length > length * 2
            ? selectedNS.substring(with: NSRange(location: length, length: selectedNS.length - length * 2))
            : ""
        // Markers at both ends of the selection are taken off only when
        // they are one pair: `**a** and **b**` is two, and stripping its
        // outer markers would leave `a** and **b`.
        // The one exception: taking the italic off `***word***` leaves the
        // bold markers, which are stars too.
        func isOnePair(_ inner: String) -> Bool {
            if !inner.contains(marker) { return true }
            guard isSingleStar, inner.count > 4, inner.hasPrefix("**"), inner.hasSuffix("**") else { return false }
            return !inner.dropFirst(2).dropLast(2).contains("*")
        }
        if !inner.isEmpty, selected.hasPrefix(marker), selected.hasSuffix(marker), isOnePair(inner),
           !isSingleStar || !selected.hasPrefix("**") || selected.hasPrefix("***") {
            return TextEdit(
                range: selection,
                replacement: inner,
                selection: NSRange(location: selection.location, length: (inner as NSString).length)
            )
        }

        return TextEdit(
            range: selection,
            replacement: marker + selected + marker,
            selection: NSRange(location: selection.location + length, length: selection.length)
        )
    }
}
