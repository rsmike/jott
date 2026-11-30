import XCTest

/// `Editing.lineRange`, and checks that what the editing commands write is
/// what `Markup` and `ListItem` then read: the two halves have to agree for
/// the editor to style what a shortcut just typed.
final class EditingRoundTripTests: XCTestCase {
    // MARK: - lineRange

    func test_lineRange_isTheLineHoldingTheLocation_withoutItsTerminator() {
        let text = "a\nbc\n" as NSString
        XCTAssertEqual(Editing.lineRange(in: text, at: 0), r(0, 1))
        XCTAssertEqual(Editing.lineRange(in: text, at: 1), r(0, 1), "the end of a line belongs to that line")
        XCTAssertEqual(Editing.lineRange(in: text, at: 2), r(2, 2))
        XCTAssertEqual(Editing.lineRange(in: text, at: 3), r(2, 2))
        XCTAssertEqual(Editing.lineRange(in: text, at: 4), r(2, 2))
        XCTAssertEqual(Editing.lineRange(in: text, at: 5), r(5, 0), "the empty last line")
    }

    func test_lineRange_ofEmptyText() {
        XCTAssertEqual(Editing.lineRange(in: "", at: 0), r(0, 0))
    }

    func test_lineRange_clampsLocationsOutsideTheText() {
        let text = "ab\ncd" as NSString
        XCTAssertEqual(Editing.lineRange(in: text, at: -5), r(0, 2))
        XCTAssertEqual(Editing.lineRange(in: text, at: 99), r(3, 2))
    }

    func test_lineRange_excludesACRLFTerminator() {
        let text = "ab\r\ncd" as NSString
        XCTAssertEqual(Editing.lineRange(in: text, at: 1), r(0, 2))
        XCTAssertEqual(Editing.lineRange(in: text, at: 4), r(4, 2))
    }

    func test_lineRange_agreesWithMarkupLines() {
        let text = "# h\n\n- a\r\n```\ncode\n```\nlast"
        let ns = text as NSString
        for line in Markup.parse(text) {
            XCTAssertEqual(Editing.lineRange(in: ns, at: line.range.location), line.range)
            XCTAssertEqual(Editing.lineRange(in: ns, at: NSMaxRange(line.range)), line.range)
        }
    }

    // MARK: - Wrapping gives the style it stands for

    private func kinds(in text: String, covering range: NSRange) -> [Markup.Kind] {
        Markup.parse(text).flatMap(\.spans).filter { $0.range == range }.map(\.kind)
    }

    private func wrapped(_ marker: String, _ marked: String) throws -> (text: String, selection: NSRange) {
        let (text, selection) = Marked.parse(marked)
        let edit = try XCTUnwrap(Editing.toggleWrap(marker, in: text as NSString, selection: selection))
        return (edit.applied(to: text), edit.selection)
    }

    func test_bold_makesTheSelectionBold() throws {
        let result = try wrapped("**", "say «this» now")
        XCTAssertEqual(kinds(in: result.text, covering: result.selection), [.bold])
    }

    func test_italic_makesTheSelectionItalic() throws {
        let result = try wrapped("*", "say «this» now")
        XCTAssertEqual(kinds(in: result.text, covering: result.selection), [.italic])
    }

    func test_underline_makesTheSelectionUnderlined() throws {
        let result = try wrapped("__", "say «this» now")
        XCTAssertEqual(kinds(in: result.text, covering: result.selection), [.underline])
    }

    func test_boldThenItalic_makesTheSelectionBoth() throws {
        let bold = try wrapped("**", "say «this» now")
        let edit = try XCTUnwrap(Editing.toggleWrap("*", in: bold.text as NSString, selection: bold.selection))
        let text = edit.applied(to: bold.text)
        XCTAssertEqual(text, "say ***this*** now")
        XCTAssertEqual(Set(kinds(in: text, covering: edit.selection).map { "\($0)" }), ["bold", "italic"])
    }

    func test_italicThenBold_makesTheSelectionBoth() throws {
        let italic = try wrapped("*", "say «this» now")
        let edit = try XCTUnwrap(Editing.toggleWrap("**", in: italic.text as NSString, selection: italic.selection))
        let text = edit.applied(to: italic.text)
        XCTAssertEqual(text, "say ***this*** now")
        XCTAssertEqual(Set(kinds(in: text, covering: edit.selection).map { "\($0)" }), ["bold", "italic"])
    }

    func test_boldItalic_minusItalic_isBold_andMinusBold_isItalic() throws {
        let (text, selection) = Marked.parse("say ***«this»*** now")

        let noItalic = try XCTUnwrap(Editing.toggleWrap("*", in: text as NSString, selection: selection))
        XCTAssertEqual(kinds(in: noItalic.applied(to: text), covering: noItalic.selection), [.bold])

        let noBold = try XCTUnwrap(Editing.toggleWrap("**", in: text as NSString, selection: selection))
        XCTAssertEqual(kinds(in: noBold.applied(to: text), covering: noBold.selection), [.italic])
    }

    func test_unwrapping_leavesNoStyleAndNoStrayMarkers() throws {
        for (marker, marked) in [("**", "say **«this»** now"), ("*", "say *«this»* now"), ("__", "say __«this»__ now")] {
            let result = try wrapped(marker, marked)
            XCTAssertEqual(result.text, "say this now", marker)
            XCTAssertEqual(described(Markup.parse(result.text)[0].spans), [], marker)
        }
    }

    // MARK: - Lists

    func test_returnInAList_startsALineThatParsesAsTheSameKindOfItem() throws {
        let cases: [(String, (ListItem) -> Bool)] = [
            ("- item‸", { $0.bullet == "-" && $0.checkbox == nil }),
            ("• item‸", { $0.bullet == "•" && $0.checkbox == nil }),
            ("7. item‸", { $0.number == 8 }),
            ("- [x] item‸", { $0.bullet == "-" && $0.checkbox != nil && !$0.isChecked }),
            ("    [x] item‸", { $0.indent == "    " && $0.checkbox != nil && !$0.isChecked }),
        ]
        for (marked, isExpected) in cases {
            let (text, selection) = Marked.parse(marked)
            let edit = try XCTUnwrap(Editing.newline(in: text as NSString, selection: selection), marked)
            let result = edit.applied(to: text) as NSString
            let newLine = Editing.lineRange(in: result, at: edit.selection.location)
            let item = try XCTUnwrap(ListItem.parse(result, line: newLine), marked)
            XCTAssertTrue(isExpected(item), "\(marked.debugDescription) continued as \(item)")
            XCTAssertEqual(item.bodyStart, edit.selection.location, "the caret sits where the new item's text starts")
        }
    }

    func test_tab_movesTheHangByOneIndentUnit() throws {
        let (text, selection) = Marked.parse("- [ ] task‸")
        let before = Markup.parse(text)[0].hang
        let edit = try XCTUnwrap(Editing.indent(in: text as NSString, selection: selection, outdent: false))
        let after = Markup.parse(edit.applied(to: text))[0].hang
        XCTAssertEqual(after - before, (Editing.indentUnit as NSString).length)
    }

    func test_clickingACheckbox_flipsWhatMarkupReports() throws {
        let text = "- [ ] task"
        let toggle = try XCTUnwrap(Editing.checkboxToggle(in: text as NSString, at: 3))
        let checked = (text as NSString).replacingCharacters(in: toggle.range, with: toggle.replacement)
        let spans = Markup.parse(checked)[0].spans
        XCTAssertTrue(spans.contains(span(.checkbox(checked: true), 2, 3)))
        XCTAssertTrue(spans.contains(span(.checkedText, 6, 4)))
    }

    func test_commentToggle_makesMarkupSeeEverySelectedLineAsAComment() throws {
        let (text, selection) = Marked.parse("«# heading\n- [x] item\n    **bold**»")
        let edit = try XCTUnwrap(Editing.toggleComment(in: text as NSString, selection: selection))
        for line in Markup.parse(edit.applied(to: text)) {
            XCTAssertEqual(line.spans.map(\.kind), [.comment])
        }
    }
}
