import Foundation

/// Reads Markdown-ish structure out of plain text.
///
/// Nothing here changes the text. It only says which ranges mean what, so the
/// editor can style them in place while every character stays as typed.
enum Markup {
    enum Kind: Equatable {
        /// A whole heading line, marker included. Levels 1 to 3.
        case heading(Int)
        /// The hashes of a heading.
        case headingMarker(Int)
        /// The text between a pair of markers.
        case bold, italic, strike, underline
        /// Inline code, backticks included.
        case code
        /// Marker characters: `**`, `*`, `~~`, `__`, backticks.
        case marker
        /// A whole `//` line.
        case comment
        /// A `-` or `12.` list marker.
        case listMarker
        /// The brackets of a checkbox.
        case checkbox(checked: Bool)
        /// The text of a checked item.
        case checkedText
        /// A ``` line that opens or closes a code block.
        case fence
        /// A whole `> ` quote line, marker included.
        case quote
        /// A whole `---` divider line.
        case rule
    }

    struct Span: Equatable {
        var range: NSRange
        var kind: Kind
    }

    struct Line: Equatable {
        /// The line without its terminator, in whole-text coordinates.
        var range: NSRange
        /// How many columns wrapped lines hang under: the width of a list
        /// item's indent, marker and checkbox. Zero for ordinary lines.
        var hang: Int
        /// Inside a fenced code block, fence lines included.
        var inCodeBlock: Bool
        var spans: [Span]
    }

    /// How many columns a tab counts for when measuring `hang`.
    static let tabColumns = 4

    static func parse(_ text: String) -> [Line] {
        parse(text as NSString)
    }

    /// Every line of `text`, in order. An empty text is one empty line, and a
    /// text ending in a line break ends with an empty line.
    static func parse(_ text: NSString) -> [Line] {
        var lines: [Line] = []
        var inFence = false
        var location = 0
        let length = text.length
        while true {
            var end = location
            while end < length {
                if Unit.isLineBreak(text.character(at: end)) { break }
                end += 1
            }
            lines.append(parseLine(text, NSRange(location: location, length: end - location), &inFence))
            guard end < length else { break }
            if text.character(at: end) == Unit.carriageReturn, end + 1 < length,
               text.character(at: end + 1) == Unit.lineFeed {
                end += 1
            }
            location = end + 1
        }
        return lines
    }

    static func containsFence(_ lines: [Line]) -> Bool {
        lines.contains { $0.inCodeBlock }
    }

    // MARK: - One line

    static func parseLine(_ text: NSString, _ range: NSRange, _ inFence: inout Bool) -> Line {
        var line = Line(range: range, hang: 0, inCodeBlock: false, spans: [])
        let start = range.location
        let end = NSMaxRange(range)
        var contentStart = start
        while contentStart < end, Unit.isBlank(text.character(at: contentStart)) { contentStart += 1 }

        if hasPrefix(text, [Unit.backtick, Unit.backtick, Unit.backtick], at: contentStart, end: end) {
            line.inCodeBlock = true
            line.spans.append(Span(range: range, kind: .fence))
            inFence.toggle()
            return line
        }
        if inFence {
            line.inCodeBlock = true
            return line
        }
        if hasPrefix(text, [Unit.slash, Unit.slash], at: contentStart, end: end) {
            line.spans.append(Span(range: range, kind: .comment))
            return line
        }

        if contentStart < end, text.character(at: contentStart) == Unit.greaterThan,
           contentStart + 1 == end || Unit.isBlank(text.character(at: contentStart + 1)) {
            line.spans.append(Span(range: range, kind: .quote))
            line.spans.append(Span(range: NSRange(location: contentStart, length: 1), kind: .marker))
            var bodyStart = contentStart + 1
            while bodyStart < end, Unit.isBlank(text.character(at: bodyStart)) { bodyStart += 1 }
            line.hang = columns(text, from: start, to: bodyStart)
            line.spans += inline(text, NSRange(location: bodyStart, length: end - bodyStart))
            return line
        }
        if isRule(text, from: contentStart, to: end) {
            line.spans.append(Span(range: range, kind: .rule))
            return line
        }

        if contentStart == start {
            var hashes = 0
            while start + hashes < end, text.character(at: start + hashes) == Unit.hash { hashes += 1 }
            if (1...3).contains(hashes), start + hashes < end, text.character(at: start + hashes) == Unit.space {
                line.spans.append(Span(range: range, kind: .heading(hashes)))
                line.spans.append(Span(range: NSRange(location: start, length: hashes), kind: .headingMarker(hashes)))
                let bodyStart = start + hashes + 1
                line.spans += inline(text, NSRange(location: bodyStart, length: end - bodyStart))
                return line
            }
        }

        if let item = ListItem.parse(text, line: range) {
            // A typographic bullet is left in the text colour; only the
            // typed markers are dimmed.
            if let marker = item.marker, item.bullet != "•" {
                line.spans.append(Span(range: marker, kind: .listMarker))
            }
            if let checkbox = item.checkbox {
                line.spans.append(Span(range: checkbox, kind: .checkbox(checked: item.isChecked)))
            }
            line.hang = columns(text, from: start, to: item.bodyStart)
            let body = NSRange(location: item.bodyStart, length: end - item.bodyStart)
            line.spans += inline(text, body)
            if item.isChecked, body.length > 0 {
                line.spans.append(Span(range: body, kind: .checkedText))
            }
            return line
        }

        line.spans += inline(text, NSRange(location: contentStart, length: end - contentStart))
        return line
    }

    /// Three or more dashes and nothing else (trailing spaces aside).
    private static func isRule(_ text: NSString, from start: Int, to end: Int) -> Bool {
        var i = start
        while i < end, text.character(at: i) == Unit.dash { i += 1 }
        guard i - start >= 3 else { return false }
        while i < end, Unit.isBlank(text.character(at: i)) { i += 1 }
        return i == end
    }

    private static func hasPrefix(_ text: NSString, _ prefix: [unichar], at location: Int, end: Int) -> Bool {
        guard location + prefix.count <= end else { return false }
        for (offset, unit) in prefix.enumerated() where text.character(at: location + offset) != unit {
            return false
        }
        return true
    }

    private static func columns(_ text: NSString, from start: Int, to end: Int) -> Int {
        var count = 0
        var i = start
        while i < end {
            count += text.character(at: i) == Unit.tab ? tabColumns : 1
            i += 1
        }
        return count
    }

    // MARK: - Inline

    private struct Run {
        var location: Int
        var length: Int
        var unit: unichar
        var canOpen: Bool
        var canClose: Bool
    }

    /// Inline code, then `**bold**`, `*italic*`, `***both***`,
    /// `~~strike~~` and `__underline__` in what is left.
    ///
    /// A marker opens only when the next character is not whitespace and
    /// closes only when the previous one is not, so `2 * 3` and a lone `*`
    /// are left alone. Underscores must also sit at a word boundary, so
    /// `some__var__name` is left alone. Pairs may nest and combine.
    static func inline(_ text: NSString, _ range: NSRange) -> [Span] {
        guard range.length > 0 else { return [] }
        let start = range.location
        let end = NSMaxRange(range)
        var spans: [Span] = []
        var codeRanges: [NSRange] = []

        var i = start
        while i < end {
            guard text.character(at: i) == Unit.backtick else {
                i += 1
                continue
            }
            var j = i + 1
            while j < end, text.character(at: j) != Unit.backtick { j += 1 }
            guard j < end, j > i + 1 else {
                i += 1
                continue
            }
            let whole = NSRange(location: i, length: j - i + 1)
            spans.append(Span(range: whole, kind: .code))
            spans.append(Span(range: NSRange(location: i, length: 1), kind: .marker))
            spans.append(Span(range: NSRange(location: j, length: 1), kind: .marker))
            codeRanges.append(whole)
            i = j + 1
        }

        var runs: [Run] = []
        i = start
        while i < end {
            if let code = codeRanges.first(where: { NSLocationInRange(i, $0) }) {
                i = NSMaxRange(code)
                continue
            }
            let unit = text.character(at: i)
            guard unit == Unit.star || unit == Unit.tilde || unit == Unit.underscore else {
                i += 1
                continue
            }
            var j = i
            while j < end, text.character(at: j) == unit { j += 1 }
            let length = j - i
            let isUsable = unit == Unit.star ? length <= 3 : length == 2
            if isUsable {
                let before: unichar? = i > start ? text.character(at: i - 1) : nil
                let after: unichar? = j < end ? text.character(at: j) : nil
                var canOpen = after.map { !Unit.isWhitespace($0) } ?? false
                var canClose = before.map { !Unit.isWhitespace($0) } ?? false
                if unit == Unit.underscore {
                    if let before, Unit.isAlphanumeric(before) { canOpen = false }
                    if let after, Unit.isAlphanumeric(after) { canClose = false }
                }
                runs.append(Run(location: i, length: length, unit: unit, canOpen: canOpen, canClose: canClose))
            }
            i = j
        }

        var open: [Run] = []
        for run in runs {
            if run.canClose,
               let index = open.lastIndex(where: { $0.unit == run.unit && $0.length == run.length }) {
                let opener = open[index]
                let contentStart = opener.location + opener.length
                let content = NSRange(location: contentStart, length: run.location - contentStart)
                if content.length > 0 {
                    open.removeSubrange(index...)
                    spans.append(Span(range: NSRange(location: opener.location, length: opener.length), kind: .marker))
                    spans.append(Span(range: NSRange(location: run.location, length: run.length), kind: .marker))
                    switch (run.unit, run.length) {
                    case (Unit.star, 1):
                        spans.append(Span(range: content, kind: .italic))
                    case (Unit.star, 2):
                        spans.append(Span(range: content, kind: .bold))
                    case (Unit.star, _):
                        spans.append(Span(range: content, kind: .bold))
                        spans.append(Span(range: content, kind: .italic))
                    case (Unit.tilde, _):
                        spans.append(Span(range: content, kind: .strike))
                    default:
                        spans.append(Span(range: content, kind: .underline))
                    }
                    continue
                }
            }
            if run.canOpen { open.append(run) }
        }

        return spans
    }
}
