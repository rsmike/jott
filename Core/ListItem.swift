import Foundation

/// UTF-16 code units the parsers compare against.
enum Unit {
    static let tab: unichar = 0x09
    static let lineFeed: unichar = 0x0A
    static let carriageReturn: unichar = 0x0D
    static let space: unichar = 0x20
    static let hash: unichar = 0x23
    static let star: unichar = 0x2A
    static let dash: unichar = 0x2D
    static let dot: unichar = 0x2E
    static let greaterThan: unichar = 0x3E
    static let slash: unichar = 0x2F
    static let upperX: unichar = 0x58
    static let leftBracket: unichar = 0x5B
    static let rightBracket: unichar = 0x5D
    static let underscore: unichar = 0x5F
    static let backtick: unichar = 0x60
    static let lowerX: unichar = 0x78
    static let tilde: unichar = 0x7E
    static let bullet: unichar = 0x2022

    static func isBlank(_ unit: unichar) -> Bool { unit == space || unit == tab }
    static func isDigit(_ unit: unichar) -> Bool { unit >= 0x30 && unit <= 0x39 }
    static func isX(_ unit: unichar) -> Bool { unit == lowerX || unit == upperX }

    static func isWhitespace(_ unit: unichar) -> Bool {
        guard let scalar = Unicode.Scalar(unit) else { return false }
        return CharacterSet.whitespacesAndNewlines.contains(scalar)
    }

    /// Half of a surrogate pair (an emoji, say) is not a word character.
    static func isAlphanumeric(_ unit: unichar) -> Bool {
        guard let scalar = Unicode.Scalar(unit) else { return false }
        return CharacterSet.alphanumerics.contains(scalar)
    }

    /// Everything NSString counts as ending a line, so the parser and the
    /// editing commands always agree on what a line is.
    static func isLineBreak(_ unit: unichar) -> Bool {
        unit == lineFeed || unit == carriageReturn || unit == 0x2028 || unit == 0x2029 || unit == 0x85
    }
}

/// A line that starts with a list marker, a checkbox, or both.
///
/// Recognised shapes, each after optional indentation:
/// `- text`, `• text`, `1. text`, `[ ] text`, `[x] text`, `[] text`,
/// `- [ ] text`, `- [x] text`. A marker needs a space after it, so `-5`,
/// `---` and `3.14` are ordinary text.
struct ListItem: Equatable {
    /// The leading whitespace, as typed.
    var indent: String
    /// The `-`, `•` or `12.` in whole-text coordinates.
    var marker: NSRange?
    /// `"-"` or `"•"` for a bulleted item.
    var bullet: String?
    /// The number of a numbered item.
    var number: Int?
    /// The `[ ]`, `[x]` or `[]` in whole-text coordinates.
    var checkbox: NSRange?
    var isChecked: Bool
    /// Where the item's own text starts, in whole-text coordinates.
    var bodyStart: Int

    /// `line` is the line's range without its terminator.
    static func parse(_ text: NSString, line: NSRange) -> ListItem? {
        let start = line.location
        let end = NSMaxRange(line)
        var i = start
        while i < end, Unit.isBlank(text.character(at: i)) { i += 1 }
        guard i < end else { return nil }

        var item = ListItem(
            indent: text.substring(with: NSRange(location: start, length: i - start)),
            marker: nil, bullet: nil, number: nil, checkbox: nil, isChecked: false, bodyStart: i
        )

        let first = text.character(at: i)
        var j = i
        if first == Unit.dash || first == Unit.bullet, i + 1 < end, Unit.isBlank(text.character(at: i + 1)) {
            item.marker = NSRange(location: i, length: 1)
            item.bullet = first == Unit.dash ? "-" : "•"
            j = i + 1
            while j < end, Unit.isBlank(text.character(at: j)) { j += 1 }
        } else if Unit.isDigit(first) {
            var d = i
            while d < end, Unit.isDigit(text.character(at: d)) { d += 1 }
            let digits = d - i
            guard digits <= 3, d + 1 < end, text.character(at: d) == Unit.dot, Unit.isBlank(text.character(at: d + 1))
            else { return nil }
            item.marker = NSRange(location: i, length: digits + 1)
            item.number = Int(text.substring(with: NSRange(location: i, length: digits)))
            j = d + 1
            while j < end, Unit.isBlank(text.character(at: j)) { j += 1 }
            item.bodyStart = j
            return item
        }

        if j < end, text.character(at: j) == Unit.leftBracket {
            var close = -1
            var checked = false
            if j + 1 < end, text.character(at: j + 1) == Unit.rightBracket {
                close = j + 1
            } else if j + 2 < end, text.character(at: j + 2) == Unit.rightBracket {
                let inner = text.character(at: j + 1)
                if inner == Unit.space {
                    close = j + 2
                } else if Unit.isX(inner) {
                    close = j + 2
                    checked = true
                }
            }
            if close >= 0, close + 1 == end || Unit.isBlank(text.character(at: close + 1)) {
                item.checkbox = NSRange(location: j, length: close - j + 1)
                item.isChecked = checked
                var body = close + 1
                while body < end, Unit.isBlank(text.character(at: body)) { body += 1 }
                item.bodyStart = body
                return item
            }
        }

        guard item.marker != nil else { return nil }
        item.bodyStart = j
        return item
    }
}
