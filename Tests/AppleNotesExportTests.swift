import XCTest

final class AppleNotesExportTests: XCTestCase {
    private func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }

    private func utcDate(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
        let components = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
        return calendar("UTC").date(from: components)!
    }

    // MARK: - Title

    func test_title_isJottNoteFromDayMonthYear() {
        XCTAssertEqual(
            AppleNotesExport.title(for: utcDate(2026, 11, 30), calendar: calendar("UTC")),
            "Jott Note from 30.11.2026"
        )
    }

    func test_title_padsDayAndMonthToTwoDigits() {
        XCTAssertEqual(
            AppleNotesExport.title(for: utcDate(2027, 3, 5), calendar: calendar("UTC")),
            "Jott Note from 05.03.2027"
        )
    }

    func test_title_usesTheCalendarsTimeZone() {
        // 23:30 UTC on 30 November is already 1 December in Tokyo
        // and still 30 November in Los Angeles.
        let lateEvening = utcDate(2026, 11, 30, 23, 30)
        XCTAssertEqual(AppleNotesExport.title(for: lateEvening, calendar: calendar("UTC")), "Jott Note from 30.11.2026")
        XCTAssertEqual(AppleNotesExport.title(for: lateEvening, calendar: calendar("Asia/Tokyo")), "Jott Note from 01.12.2026")
        XCTAssertEqual(
            AppleNotesExport.title(for: lateEvening, calendar: calendar("America/Los_Angeles")),
            "Jott Note from 30.11.2026"
        )
    }

    func test_title_acrossNewYear() {
        let newYearsEve = utcDate(2026, 12, 31, 23, 30)
        XCTAssertEqual(AppleNotesExport.title(for: newYearsEve, calendar: calendar("UTC")), "Jott Note from 31.12.2026")
        XCTAssertEqual(AppleNotesExport.title(for: newYearsEve, calendar: calendar("Asia/Tokyo")), "Jott Note from 01.01.2027")
    }

    func test_title_usesTheCalendarYear_notTheWeekBasedYear() {
        // 1 January 2027 is a Friday in ISO week 53 of 2026.
        XCTAssertEqual(
            AppleNotesExport.title(for: utcDate(2027, 1, 1), calendar: calendar("UTC")),
            "Jott Note from 01.01.2027"
        )
    }

    // MARK: - Escaping

    func test_escape_ampersandAnglesAndQuotes() {
        XCTAssertEqual(AppleNotesExport.escape("a & b"), "a &amp; b")
        XCTAssertEqual(AppleNotesExport.escape("1 < 2 > 0"), "1 &lt; 2 &gt; 0")
        XCTAssertEqual(AppleNotesExport.escape("say \"hi\""), "say &quot;hi&quot;")
    }

    func test_escape_htmlTag() {
        XCTAssertEqual(
            AppleNotesExport.escape("<script>alert(\"x\")</script>"),
            "&lt;script&gt;alert(&quot;x&quot;)&lt;/script&gt;"
        )
    }

    func test_escape_doesNotDoubleEscapeItsOwnOutput_butDoesEscapeTypedEntities() {
        // "<" must come out as "&lt;", not "&amp;lt;".
        XCTAssertEqual(AppleNotesExport.escape("<"), "&lt;")
        // An entity the user typed is text, so its ampersand is escaped.
        XCTAssertEqual(AppleNotesExport.escape("&lt;"), "&amp;lt;")
        XCTAssertEqual(AppleNotesExport.escape("&amp;"), "&amp;amp;")
    }

    func test_escape_leavesOrdinaryTextAndMarkersAlone() {
        XCTAssertEqual(AppleNotesExport.escape("plain text"), "plain text")
        XCTAssertEqual(AppleNotesExport.escape("**bold** - [x] `code` # 😀"), "**bold** - [x] `code` # 😀")
        XCTAssertEqual(AppleNotesExport.escape(""), "")
    }

    func test_escapeLine_keepsLeadingSpacesAsNonBreakingSpaces() {
        XCTAssertEqual(AppleNotesExport.escapeLine("    - nested"), "&nbsp;&nbsp;&nbsp;&nbsp;- nested")
        XCTAssertEqual(AppleNotesExport.escapeLine("  two"), "&nbsp;&nbsp;two")
    }

    func test_escapeLine_aLeadingTabIsFourNonBreakingSpaces() {
        XCTAssertEqual(AppleNotesExport.escapeLine("\t- nested"), "&nbsp;&nbsp;&nbsp;&nbsp;- nested")
        XCTAssertEqual(AppleNotesExport.escapeLine("\t  x"), "&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;x")
    }

    func test_escapeLine_onlyLeadingWhitespaceIsConverted() {
        XCTAssertEqual(AppleNotesExport.escapeLine("  a b  c"), "&nbsp;&nbsp;a b  c")
        XCTAssertEqual(AppleNotesExport.escapeLine("no indent"), "no indent")
    }

    func test_escapeLine_escapesTheRestOfTheLine() {
        XCTAssertEqual(AppleNotesExport.escapeLine("  a < b & c"), "&nbsp;&nbsp;a &lt; b &amp; c")
    }

    // MARK: - HTML body

    func test_html_startsWithTheTitle_asTheFirstElement() {
        let html = AppleNotesExport.html(title: "Jott Note from 30.11.2026", text: "body")
        XCTAssertTrue(html.hasPrefix("<div><h1>Jott Note from 30.11.2026</h1></div><div><br></div>"), html)
        XCTAssertEqual(html, "<div><h1>Jott Note from 30.11.2026</h1></div><div><br></div><div>body</div>")
    }

    func test_html_eachLineIsItsOwnDiv_inOrder() {
        XCTAssertEqual(
            AppleNotesExport.html(title: "T", text: "one\ntwo\nthree"),
            "<div><h1>T</h1></div><div><br></div><div>one</div><div>two</div><div>three</div>"
        )
    }

    func test_html_emptyLinesBecomeABreakDiv() {
        XCTAssertEqual(
            AppleNotesExport.html(title: "T", text: "one\n\ntwo"),
            "<div><h1>T</h1></div><div><br></div><div>one</div><div><br></div><div>two</div>"
        )
        XCTAssertEqual(
            AppleNotesExport.html(title: "T", text: "one\n\n\ntwo"),
            "<div><h1>T</h1></div><div><br></div><div>one</div><div><br></div><div><br></div><div>two</div>"
        )
    }

    func test_html_keepsLeadingIndentation() {
        XCTAssertEqual(
            AppleNotesExport.html(title: "T", text: "- a\n    - b\n\t- c"),
            "<div><h1>T</h1></div><div><br></div><div>- a</div>"
                + "<div>&nbsp;&nbsp;&nbsp;&nbsp;- b</div>"
                + "<div>&nbsp;&nbsp;&nbsp;&nbsp;- c</div>"
        )
    }

    func test_html_escapesTheText() {
        XCTAssertEqual(
            AppleNotesExport.html(title: "T", text: "<b>bold</b> & \"quoted\""),
            "<div><h1>T</h1></div><div><br></div><div>&lt;b&gt;bold&lt;/b&gt; &amp; &quot;quoted&quot;</div>"
        )
    }

    func test_html_escapesTheTitle() {
        XCTAssertEqual(
            AppleNotesExport.html(title: "A & B <c>", text: "x"),
            "<div><h1>A &amp; B &lt;c&gt;</h1></div><div><br></div><div>x</div>"
        )
    }

    func test_html_leavesMarkdownMarkersVisible() {
        XCTAssertEqual(
            AppleNotesExport.html(title: "T", text: "# Head\n- [x] **done**\n// note"),
            "<div><h1>T</h1></div><div><br></div><div># Head</div><div>- [x] **done**</div><div>// note</div>"
        )
    }

    func test_html_crlfLineEndings_leaveNoCarriageReturns() {
        let html = AppleNotesExport.html(title: "T", text: "one\r\n\r\ntwo\r\n")
        XCTAssertFalse(html.contains("\r"))
        XCTAssertEqual(html, "<div><h1>T</h1></div><div><br></div><div>one</div><div><br></div><div>two</div><div><br></div>")
    }

    /// A bare `\r` is a line break to Markup, TextStats and the editing
    /// commands, so "line for line" should hold for it here as well.
    func test_html_loneCarriageReturns_areLineBreaksToo() {
        let html = AppleNotesExport.html(title: "T", text: "one\rtwo")
        XCTAssertFalse(html.contains("\r"))
        XCTAssertEqual(html, "<div><h1>T</h1></div><div><br></div><div>one</div><div>two</div>")
    }

    func test_html_hasNoRawLineBreaks() {
        let html = AppleNotesExport.html(title: "T", text: "a\nb\n\nc\n")
        XCTAssertFalse(html.contains("\n"))
    }

    func test_html_onlyTheTitleIsAHeading() {
        let html = AppleNotesExport.html(title: "T", text: "# one\n## two")
        XCTAssertEqual(html.components(separatedBy: "<h1>").count - 1, 1)
    }

    /// Line for line: a trailing line break is a final empty line, and an
    /// empty note is one empty line. Not spelled out in the doc comment.
    func test_undocumented_html_trailingBreakAndEmptyText_giveOneBreakDiv() {
        XCTAssertEqual(AppleNotesExport.html(title: "T", text: "a\n"), "<div><h1>T</h1></div><div><br></div><div>a</div><div><br></div>")
        XCTAssertEqual(AppleNotesExport.html(title: "T", text: ""), "<div><h1>T</h1></div><div><br></div><div><br></div>")
    }

    // MARK: - osascript arguments

    func test_arguments_areDashE_theScript_andTheHTML() {
        let arguments = AppleNotesExport.arguments(title: "Jott Note from 30.11.2026", text: "one\n  two")
        XCTAssertEqual(arguments.count, 3)
        XCTAssertEqual(arguments[0], "-e")
        XCTAssertEqual(arguments[1], AppleNotesExport.script)
        XCTAssertEqual(arguments[2], AppleNotesExport.html(title: "Jott Note from 30.11.2026", text: "one\n  two"))
    }

    func test_arguments_neverSpliceNoteTextIntoTheScript() {
        let hostile = "\" & (do shell script \"echo pwned\") & \""
        let arguments = AppleNotesExport.arguments(title: hostile, text: hostile)
        XCTAssertEqual(arguments[1], AppleNotesExport.script, "the script is the same whatever the note says")
        XCTAssertFalse(arguments[1].contains("pwned"))
        XCTAssertFalse(AppleNotesExport.script.contains("pwned"))
    }

    func test_script_takesTheBodyFromItsFirstArgument_andMakesANoteInNotes() {
        let script = AppleNotesExport.script
        XCTAssertTrue(script.contains("on run argv"))
        XCTAssertTrue(script.contains("item 1 of argv"))
        XCTAssertTrue(script.contains("tell application \"Notes\""))
        XCTAssertTrue(script.contains("make new note"))
    }
}
