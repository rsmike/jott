import XCTest

// Shared helpers for the Core tests. Nothing here touches real user data:
// every directory handed out is a fresh one under the system temp folder.

func r(_ location: Int, _ length: Int) -> NSRange {
    NSRange(location: location, length: length)
}

// MARK: - Temporary directories

enum Scratch {
    /// A unique path under the temp folder. Not created: `NoteStore.save`
    /// is expected to create its own directory.
    static func newDirectoryURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("JottTests-\(UUID().uuidString)", isDirectory: true)
    }

    static func remove(_ url: URL?) {
        guard let url else { return }
        try? FileManager.default.removeItem(at: url)
    }

    static func fileNames(in directory: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []).sorted()
    }
}

// MARK: - Text with the selection drawn in

/// Test notation for a text plus a selection:
/// `‸` is the caret, `«` and `»` enclose a selected range.
/// Offsets are UTF-16, like everything in `Editing`.
enum Marked {
    static let caret: unichar = 0x2038
    static let open: unichar = 0x00AB
    static let close: unichar = 0x00BB

    static func parse(_ source: String, file: StaticString = #filePath, line: UInt = #line) -> (text: String, selection: NSRange) {
        var units: [unichar] = []
        var caretAt: Int?
        var openAt: Int?
        var closeAt: Int?
        for unit in source.utf16 {
            switch unit {
            case caret: caretAt = units.count
            case open: openAt = units.count
            case close: closeAt = units.count
            default: units.append(unit)
            }
        }
        let text = String(utf16CodeUnits: units, count: units.count)
        if let openAt, let closeAt, caretAt == nil {
            return (text, NSRange(location: openAt, length: closeAt - openAt))
        }
        if let caretAt, openAt == nil, closeAt == nil {
            return (text, NSRange(location: caretAt, length: 0))
        }
        XCTFail("Marked text needs either one ‸ or a «…» pair: \(source.debugDescription)", file: file, line: line)
        return (text, NSRange(location: 0, length: 0))
    }

    static func render(_ text: String, _ selection: NSRange) -> String {
        let ns = NSMutableString(string: text)
        guard selection.location >= 0, NSMaxRange(selection) <= ns.length else {
            return "\(text) <selection \(selection.location)+\(selection.length) is out of bounds>"
        }
        if selection.length == 0 {
            ns.insert("‸", at: selection.location)
        } else {
            ns.insert("»", at: NSMaxRange(selection))
            ns.insert("«", at: selection.location)
        }
        return ns as String
    }
}

extension TextEdit {
    /// The whole text after this edit.
    func applied(to text: String) -> String {
        (text as NSString).replacingCharacters(in: range, with: replacement)
    }
}

/// Runs `edit` on the marked text `before` and compares the resulting text
/// and selection with the marked text `after`. `after == nil` means the edit
/// must decline (return nil).
func assertEdit(
    _ before: String,
    _ after: String?,
    file: StaticString = #filePath,
    line: UInt = #line,
    _ edit: (NSString, NSRange) -> TextEdit?
) {
    let (text, selection) = Marked.parse(before, file: file, line: line)
    let result = edit(text as NSString, selection)
    guard let after else {
        if let result {
            XCTFail(
                "Expected no edit for \(before.debugDescription), got \(Marked.render(result.applied(to: text), result.selection).debugDescription)",
                file: file, line: line
            )
        }
        return
    }
    guard let result else {
        XCTFail("Expected \(after.debugDescription) from \(before.debugDescription), got nil", file: file, line: line)
        return
    }
    guard result.range.location >= 0, NSMaxRange(result.range) <= (text as NSString).length else {
        XCTFail("Edit range \(result.range) is outside the text \(text.debugDescription)", file: file, line: line)
        return
    }
    XCTAssertEqual(
        Marked.render(result.applied(to: text), result.selection), after,
        "from \(before.debugDescription)", file: file, line: line
    )
}

// MARK: - Markup spans

func span(_ kind: Markup.Kind, _ location: Int, _ length: Int) -> Markup.Span {
    Markup.Span(range: NSRange(location: location, length: length), kind: kind)
}

/// Spans as sorted, readable strings, so comparisons do not depend on the
/// order the parser happens to emit them in and failures are legible.
func described(_ spans: [Markup.Span]) -> [String] {
    spans
        .sorted {
            ($0.range.location, $0.range.length, String(describing: $0.kind))
                < ($1.range.location, $1.range.length, String(describing: $1.kind))
        }
        .map { "\($0.kind) @\($0.range.location)+\($0.range.length)" }
}

/// Asserts that `line` carries exactly `expected`, in any order.
func assertSpans(_ line: Markup.Line, _ expected: [Markup.Span], file: StaticString = #filePath, line lineNumber: UInt = #line) {
    XCTAssertEqual(described(line.spans), described(expected), file: file, line: lineNumber)
}
