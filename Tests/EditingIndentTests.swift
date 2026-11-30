import XCTest

/// Tab and Shift+Tab on list items. `‸` is the caret, `«…»` a selection.
final class EditingIndentTests: XCTestCase {
    private func assertTab(_ before: String, _ after: String?, file: StaticString = #filePath, line: UInt = #line) {
        assertEdit(before, after, file: file, line: line) { Editing.indent(in: $0, selection: $1, outdent: false) }
    }

    private func assertShiftTab(_ before: String, _ after: String?, file: StaticString = #filePath, line: UInt = #line) {
        assertEdit(before, after, file: file, line: line) { Editing.indent(in: $0, selection: $1, outdent: true) }
    }

    func test_indentUnit_isFourSpaces() {
        XCTAssertEqual(Editing.indentUnit, "  ")
    }

    // MARK: - Indenting

    func test_tab_indentsAListItemByTwoSpaces() {
        assertTab("- item‸", "  - item‸")
    }

    func test_tab_worksOnEveryKindOfItem() {
        assertTab("• dot‸", "  • dot‸")
        assertTab("1. one‸", "  1. one‸")
        assertTab("[ ] task‸", "  [ ] task‸")
        assertTab("- [x] done‸", "  - [x] done‸")
    }

    func test_tab_onAnAlreadyIndentedItem_addsAnotherLevel() {
        assertTab("  - item‸", "    - item‸")
    }

    func test_tab_onAnEmptyItem_indentsIt() {
        assertTab("- ‸", "  - ‸")
    }

    func test_tab_caretStaysWithItsText() {
        assertTab("- it‸em", "  - it‸em")
        assertTab("‸- item", "  ‸- item")
        assertTab("- ‸item", "  - ‸item")
    }

    func test_tab_touchesOnlyTheCaretLine() {
        assertTab("- a\n- b‸\n- c", "- a\n  - b‸\n- c")
        assertTab("- a‸\n- b", "  - a‸\n- b")
        assertTab("- a\n- b‸", "- a\n  - b‸")
    }

    func test_tab_onANonListLine_declines() {
        assertTab("hello‸", nil)
        assertTab("‸", nil)
        assertTab("# Heading‸", nil)
        assertTab("-5‸", nil)
        assertTab("- a\nplain‸\n- b", nil)
    }

    func test_tab_onTheEmptyLineAfterAList_declines() {
        assertTab("- a\n‸", nil)
    }

    // MARK: - Outdenting

    func test_shiftTab_outdentsAListItemByFourSpaces() {
        assertShiftTab("  - item‸", "- item‸")
    }

    func test_shiftTab_removesOneLevelAtATime() {
        assertShiftTab("    - item‸", "  - item‸")
    }

    func test_shiftTab_caretStaysWithItsText() {
        assertShiftTab("  - it‸em", "- it‸em")
        assertShiftTab("  ‸- item", "‸- item")
    }

    func test_shiftTab_caretInsideTheRemovedIndent_landsAtLineStart() {
        assertShiftTab(" ‸ - item", "‸- item")
        assertShiftTab("a\n ‸ - item", "a\n‸- item")
    }

    func test_shiftTab_onAnUnindentedItem_declines() {
        assertShiftTab("- item‸", nil)
        assertShiftTab("1. item‸", nil)
    }

    func test_shiftTab_onANonListLine_declines() {
        assertShiftTab("  hello‸", nil)
        assertShiftTab("hello‸", nil)
    }

    func test_shiftTab_touchesOnlyTheCaretLine() {
        assertShiftTab("  - a\n  - b‸\n  - c", "  - a\n- b‸\n  - c")
    }

    func test_shiftTab_removesATabIndent() {
        assertShiftTab("\t- item‸", "- item‸")
    }

    func test_shiftTab_withLessThanOneLevel_removesWhatIsThere() {
        assertShiftTab("  - item‸", "- item‸")
    }

    // MARK: - Several lines selected

    func test_tab_indentsEveryListLineInTheSelection_andLeavesOthersAlone() {
        let (text, selection) = Marked.parse("«- a\nplain\n- b»")
        let edit = Editing.indent(in: text as NSString, selection: selection, outdent: false)
        XCTAssertEqual(edit?.applied(to: text), "  - a\nplain\n  - b")
    }

    func test_shiftTab_outdentsEveryListLineInTheSelection_andLeavesOthersAlone() {
        let (text, selection) = Marked.parse("«  - a\n  plain\n  - b»")
        let edit = Editing.indent(in: text as NSString, selection: selection, outdent: true)
        XCTAssertEqual(edit?.applied(to: text), "- a\n  plain\n- b")
    }

    func test_partialSelectionAcrossLines_stillMovesWholeLines() {
        let (text, selection) = Marked.parse("- o«ne\n- tw»o\n- three")
        let edit = Editing.indent(in: text as NSString, selection: selection, outdent: false)
        XCTAssertEqual(edit?.applied(to: text), "  - one\n  - two\n- three")
    }

    func test_selectionWithNoListLine_declines() {
        assertTab("«plain\ntext»", nil)
        assertShiftTab("«  plain\n  text»", nil)
    }

    func test_shiftTab_whenNoSelectedItemIsIndented_declines() {
        assertShiftTab("«- a\n- b»", nil)
        assertShiftTab("«- a\nplain\n- b»", nil)
    }

    func test_shiftTab_outdentsOnlyTheItemsThatAreIndented() {
        let (text, selection) = Marked.parse("«  - a\n- b»")
        let edit = Editing.indent(in: text as NSString, selection: selection, outdent: true)
        XCTAssertEqual(edit?.applied(to: text), "- a\n- b")
    }

    func test_linesOutsideTheSelection_areUntouched() {
        let (text, selection) = Marked.parse("- zero\n«- a\n- b»\n- after")
        let edit = Editing.indent(in: text as NSString, selection: selection, outdent: false)
        XCTAssertEqual(edit?.applied(to: text), "- zero\n  - a\n  - b\n- after")
    }

    func test_crlfLineEndings_arePreserved() {
        let (text, selection) = Marked.parse("«- a\r\n- b»\r\nend")
        let edit = Editing.indent(in: text as NSString, selection: selection, outdent: false)
        XCTAssertEqual(edit?.applied(to: text), "  - a\r\n  - b\r\nend")
    }

    /// The doc comment does not say what happens to a range selection. The
    /// code selects the moved lines whole (without the final line break), so
    /// Tab can be pressed again; pinned here as observed behaviour.
    func test_undocumented_rangeSelection_becomesTheWholeMovedLines() {
        assertTab("«- a\nplain\n- b»", "«  - a\nplain\n  - b»")
        assertTab("- o«ne\n- tw»o\n- three", "«  - one\n  - two»\n- three")
        assertShiftTab("«  - a\n  - b»\nend", "«- a\n- b»\nend")
    }

    /// Whatever the selection rule is, it should not depend on the kind of
    /// line break: `\r\n` text is accepted everywhere else in Core.
    func test_rangeSelection_inCRLFText_matchesTheLFBehaviour() {
        assertTab("«- a\n- b»\nend", "«  - a\n  - b»\nend")
        assertTab("«- a\r\n- b»\r\nend", "«  - a\r\n  - b»\r\nend")
    }

    func test_indentThenOutdent_roundTripsTextAndCaret() {
        let (text, selection) = Marked.parse("- a\n- it‸em\n- c")
        guard let indented = Editing.indent(in: text as NSString, selection: selection, outdent: false) else {
            return XCTFail("indent declined")
        }
        let middle = indented.applied(to: text)
        guard let outdented = Editing.indent(in: middle as NSString, selection: indented.selection, outdent: true) else {
            return XCTFail("outdent declined")
        }
        XCTAssertEqual(Marked.render(outdented.applied(to: middle), outdented.selection), "- a\n- it‸em\n- c")
    }
}

/// One level is two spaces; what Shift+Tab does with other indentation.
final class IndentUnitTests: XCTestCase {
    private func outdent(_ text: String, caret: Int) -> String? {
        let ns = text as NSString
        guard let edit = Editing.indent(in: ns, selection: NSRange(location: caret, length: 0), outdent: true) else { return nil }
        return ns.replacingCharacters(in: edit.range, with: edit.replacement)
    }

    func test_oneLevel_isTwoSpaces() {
        XCTAssertEqual(Editing.indentUnit, "  ")
    }

    func test_shiftTab_takesAnOlderFourSpaceItem_outOneLevelAtATime() {
        XCTAssertEqual(outdent("    - item", caret: 6), "  - item")
        XCTAssertEqual(outdent("  - item", caret: 4), "- item")
    }

    func test_shiftTab_removesATab() {
        XCTAssertEqual(outdent("\t- item", caret: 3), "- item")
    }

    func test_shiftTab_removesASingleOddSpace() {
        XCTAssertEqual(outdent(" - item", caret: 3), "- item")
        XCTAssertEqual(outdent("   - item", caret: 5), " - item")
    }
}
