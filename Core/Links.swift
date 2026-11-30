import Foundation

/// Finds the link under a click. Links are not styled or shortened; this
/// only answers "what would Cmd+click open here".
enum Links {
    /// The only schemes that are ever opened. Anything else (`file:`,
    /// app-specific schemes) could launch or reveal something local from a
    /// line of pasted text.
    static let openableSchemes: Set<String> = ["http", "https", "mailto"]

    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    /// The link covering the character at `index`, as the URL to open: a
    /// bare `example.com` comes back as a web link, an email address as
    /// mailto. Nil when there is no link there or its scheme is not one to
    /// open.
    static func url(at index: Int, in text: NSString) -> URL? {
        link(at: index, in: text)?.url
    }

    /// The link covering the character at `index`: where it is in the text
    /// and what it opens.
    static func link(at index: Int, in text: NSString) -> (range: NSRange, url: URL)? {
        guard index >= 0, index < text.length else { return nil }
        let line = Editing.lineRange(in: text, at: index)
        return matches(in: text, range: line).first { NSLocationInRange(index, $0.range) }
    }

    /// Every link in `range` that Cmd+click would open, in order. These are
    /// the ranges that get underlined.
    static func ranges(in text: NSString, range: NSRange) -> [NSRange] {
        matches(in: text, range: range).map(\.range)
    }

    private static func matches(in text: NSString, range: NSRange) -> [(range: NSRange, url: URL)] {
        guard let detector, range.length > 0, NSMaxRange(range) <= text.length else { return [] }
        var found: [(range: NSRange, url: URL)] = []
        detector.enumerateMatches(in: text as String, options: [], range: range) { result, _, _ in
            guard let result, let detected = result.url else { return }
            // A question mark at the very end is nearly always the
            // sentence's ("have you read example.com/page?"), so it is left
            // out of both the link's range and what gets opened.
            let whole = text.substring(with: result.range)
            let questionMarks = whole.reversed().prefix { $0 == "?" }.count
            let linkRange = NSRange(location: result.range.location, length: result.range.length - questionMarks)
            var address = detected.absoluteString
            var toDrop = questionMarks
            while toDrop > 0, address.hasSuffix("?") {
                address.removeLast()
                toDrop -= 1
            }
            guard linkRange.length > 0,
                  let url = URL(string: address),
                  let scheme = url.scheme?.lowercased(), openableSchemes.contains(scheme)
            else { return }
            found.append((linkRange, url))
        }
        return found
    }
}
