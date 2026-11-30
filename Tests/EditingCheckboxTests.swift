import XCTest

/// Clicking a checkbox, and tidying a box that was checked by typing `x`.
/// `‸` is the caret.
final class EditingCheckboxTests: XCTestCase {
    // MARK: - checkboxToggle

    /// The text after toggling at `location`, or nil when nothing toggles.
    private func toggled(_ text: String, at location: Int) -> String? {
        guard let edit = Editing.checkboxToggle(in: text as NSString, at: location) else { return nil }
        return (text as NSString).replacingCharacters(in: edit.range, with: edit.replacement)
    }

    func test_toggle_checksAnUncheckedBox_fromAnyOfItsThreeCharacters() {
        XCTAssertEqual(toggled("[ ] task", at: 0), "[x] task")
        XCTAssertEqual(toggled("[ ] task", at: 1), "[x] task")
        XCTAssertEqual(toggled("[ ] task", at: 2), "[x] task")
    }

    func test_toggle_unchecksACheckedBox() {
        XCTAssertEqual(toggled("[x] task", at: 0), "[ ] task")
        XCTAssertEqual(toggled("[x] task", at: 1), "[ ] task")
        XCTAssertEqual(toggled("[x] task", at: 2), "[ ] task")
    }

    func test_toggle_unchecksAnUppercaseBox() {
        XCTAssertEqual(toggled("[X] task", at: 1), "[ ] task")
    }

    func test_toggle_afterADash() {
        XCTAssertEqual(toggled("- [ ] task", at: 2), "- [x] task")
        XCTAssertEqual(toggled("- [ ] task", at: 3), "- [x] task")
        XCTAssertEqual(toggled("- [ ] task", at: 4), "- [x] task")
        XCTAssertEqual(toggled("- [x] task", at: 3), "- [ ] task")
    }

    func test_toggle_emptyBrackets_becomeChecked() {
        XCTAssertEqual(toggled("[] task", at: 0), "[x] task")
        XCTAssertEqual(toggled("[] task", at: 1), "[x] task")
    }

    func test_toggle_indentedBox() {
        XCTAssertEqual(toggled("    [ ] task", at: 5), "    [x] task")
        XCTAssertEqual(toggled("    - [x] task", at: 7), "    - [ ] task")
    }

    func test_toggle_boxWithNoText() {
        XCTAssertEqual(toggled("[ ]", at: 1), "[x]")
        XCTAssertEqual(toggled("- [x]", at: 3), "- [ ]")
    }

    func test_toggle_onALaterLine_changesOnlyThatBox() {
        XCTAssertEqual(toggled("[ ] a\n[ ] b\n[ ] c", at: 7), "[ ] a\n[x] b\n[ ] c")
    }

    func test_toggle_reportsTheBoxRangeAndItsReplacement() {
        let edit = Editing.checkboxToggle(in: "a\n- [ ] b" as NSString, at: 5)
        XCTAssertEqual(edit?.range, r(4, 3))
        XCTAssertEqual(edit?.replacement, "[x]")
    }

    func test_toggle_offTheBrackets_isNil() {
        XCTAssertNil(toggled("[ ] task", at: 3))   // the space after the box
        XCTAssertNil(toggled("[ ] task", at: 5))   // the text
        XCTAssertNil(toggled("- [ ] task", at: 0)) // the dash
        XCTAssertNil(toggled("- [ ] task", at: 1)) // the space after the dash
        XCTAssertNil(toggled("- [ ] task", at: 5)) // the space after the box
        XCTAssertNil(toggled("    [ ] task", at: 2)) // the indent
        XCTAssertNil(toggled("[] task", at: 2))
    }

    func test_toggle_onALineWithoutACheckbox_isNil() {
        XCTAssertNil(toggled("plain text", at: 0))
        XCTAssertNil(toggled("- item", at: 0))
        XCTAssertNil(toggled("", at: 0))
    }

    func test_toggle_checkboxInTheMiddleOfALine_isNil() {
        XCTAssertNil(toggled("todo [ ] later", at: 5))
        XCTAssertNil(toggled("todo [ ] later", at: 6))
        XCTAssertNil(toggled("todo [x] later", at: 6))
    }

    func test_toggle_onADifferentLineFromTheBox_isNil() {
        XCTAssertNil(toggled("[ ] a\nplain", at: 7))
    }

    func test_toggleTwice_restoresTheLine() {
        let once = toggled("- [ ] task", at: 3)
        XCTAssertEqual(once.flatMap { toggled($0, at: 3) }, "- [ ] task")
    }

    // MARK: - normalizedCheckbox

    private func assertNormalized(_ before: String, _ after: String?, file: StaticString = #filePath, line: UInt = #line) {
        assertEdit(before, after, file: file, line: line) { text, selection in
            Editing.normalizedCheckbox(in: text, caret: selection.location)
        }
    }

    func test_xTypedBeforeTheSpace_dropsTheSpace_caretAfterX() {
        assertNormalized("[x‸ ] task", "[x‸] task")
    }

    func test_xTypedAfterTheSpace_dropsTheSpace_caretAfterX() {
        assertNormalized("[ x‸] task", "[x‸] task")
    }

    func test_afterADash() {
        assertNormalized("- [x‸ ] task", "- [x‸] task")
        assertNormalized("- [ x‸] task", "- [x‸] task")
    }

    func test_afterABullet() {
        assertNormalized("• [x‸ ] task", "• [x‸] task")
        assertNormalized("• [ x‸] task", "• [x‸] task")
    }

    func test_uppercaseX() {
        assertNormalized("[X‸ ] task", "[X‸] task")
        assertNormalized("[ X‸] task", "[X‸] task")
        assertNormalized("- [ X‸] task", "- [X‸] task")
    }

    func test_indented() {
        assertNormalized("    [x‸ ] task", "    [x‸] task")
        assertNormalized("    [ x‸] task", "    [x‸] task")
        assertNormalized("    - [ x‸] task", "    - [x‸] task")
        assertNormalized("\t- [x‸ ] task", "\t- [x‸] task")
    }

    func test_boxWithNoTextAfterIt() {
        assertNormalized("[x‸ ]", "[x‸]")
        assertNormalized("[ x‸]", "[x‸]")
        assertNormalized("- [ x‸]", "- [x‸]")
    }

    func test_onALaterLine_usesWholeTextCoordinates() {
        assertNormalized("[ ] a\n- [ x‸] b\n[ ] c", "[ ] a\n- [x‸] b\n[ ] c")
    }

    func test_theEditRemovesExactlyTheLeftoverSpace() {
        // "[ x] task" with the caret after the x (3): the space at 1 goes.
        XCTAssertEqual(
            Editing.normalizedCheckbox(in: "[ x] task" as NSString, caret: 3),
            TextEdit(range: r(1, 1), replacement: "", selection: r(2, 0))
        )
        // "[x ] task" with the caret after the x (2): the space at 2 goes.
        XCTAssertEqual(
            Editing.normalizedCheckbox(in: "[x ] task" as NSString, caret: 2),
            TextEdit(range: r(2, 1), replacement: "", selection: r(2, 0))
        )
    }

    func test_theResultIsACheckedItem() throws {
        for source in ["[x‸ ] task", "[ x‸] task", "- [ X‸] task", "    - [x‸ ] task"] {
            let (text, selection) = Marked.parse(source)
            let edit = try XCTUnwrap(Editing.normalizedCheckbox(in: text as NSString, caret: selection.location), source)
            let result = edit.applied(to: text) as NSString
            let item = try XCTUnwrap(ListItem.parse(result, line: r(0, result.length)), source)
            XCTAssertTrue(item.isChecked, source)
        }
    }

    func test_anEmptyBox_isLeftAlone() {
        assertNormalized("[‸ ] task", nil)
        assertNormalized("[ ‸] task", nil)
        assertNormalized("- [ ‸] task", nil)
    }

    func test_aTidyCheckedBox_isLeftAlone() {
        assertNormalized("[x‸] task", nil)
        assertNormalized("- [x‸] task", nil)
        assertNormalized("[x]‸ task", nil)
    }

    func test_doubleX_isLeftAlone() {
        assertNormalized("[xx‸] task", nil)
        assertNormalized("[x‸x] task", nil)
    }

    func test_otherBracketContents_areLeftAlone() {
        assertNormalized("[ y‸] task", nil)
        assertNormalized("[y‸ ] task", nil)
        assertNormalized("[  ‸] task", nil)
    }

    func test_checkboxInTheMiddleOfALine_isLeftAlone() {
        assertNormalized("todo [ x‸] later", nil)
        assertNormalized("todo [x‸ ] later", nil)
    }

    func test_caretElsewhereOnTheLine_isLeftAlone() {
        assertNormalized("[ x] task‸", nil)
        assertNormalized("[ x] ta‸sk", nil)
        assertNormalized("- [x ] task‸", nil)
        assertNormalized("‸- [x ] task", nil)
        assertNormalized("  ‸  [ x] task", nil)
    }

    func test_caretOnAnotherLine_isLeftAlone() {
        assertNormalized("[ x] a\nb‸", nil)
        assertNormalized("a‸\n[ x] b", nil)
    }

    func test_plainLines_areLeftAlone() {
        assertNormalized("‸", nil)
        assertNormalized("plain‸", nil)
        assertNormalized("- item‸", nil)
    }
}
