import XCTest

/// Return inside lists. `‸` is the caret, `«…»` a selection.
final class EditingNewlineTests: XCTestCase {
    private func assertReturn(_ before: String, _ after: String?, file: StaticString = #filePath, line: UInt = #line) {
        assertEdit(before, after, file: file, line: line) { Editing.newline(in: $0, selection: $1) }
    }

    // MARK: - Continuing a list

    func test_dashItem_continuesWithADash() {
        assertReturn("- item‸", "- item\n- ‸")
    }

    func test_bulletItem_continuesWithABullet() {
        assertReturn("• item‸", "• item\n• ‸")
    }

    func test_numberedItem_continuesWithTheNextNumber() {
        assertReturn("1. item‸", "1. item\n2. ‸")
        assertReturn("41. item‸", "41. item\n42. ‸")
    }

    func test_numberedItem_rollsOverToTwoDigits() {
        assertReturn("9. item‸", "9. item\n10. ‸")
    }

    func test_dashCheckbox_continuesWithAnUncheckedBox() {
        assertReturn("- [ ] task‸", "- [ ] task\n- [ ] ‸")
    }

    func test_checkedDashCheckbox_continuesUnchecked() {
        assertReturn("- [x] done‸", "- [x] done\n- [ ] ‸")
    }

    func test_bareCheckbox_continuesWithAnUncheckedBox() {
        assertReturn("[ ] task‸", "[ ] task\n[ ] ‸")
    }

    func test_checkedBareCheckbox_continuesUnchecked() {
        assertReturn("[x] done‸", "[x] done\n[ ] ‸")
        assertReturn("[X] done‸", "[X] done\n[ ] ‸")
    }

    func test_emptyBracketsCheckbox_continuesWithAnUncheckedBox() {
        assertReturn("[] task‸", "[] task\n[ ] ‸")
    }

    func test_bulletCheckbox_keepsTheBullet() {
        assertReturn("• [x] done‸", "• [x] done\n• [ ] ‸")
    }

    // MARK: - Indentation

    func test_indentedItem_keepsItsIndentation() {
        assertReturn("    - item‸", "    - item\n    - ‸")
        assertReturn("  1. item‸", "  1. item\n  2. ‸")
        assertReturn("        - [x] deep‸", "        - [x] deep\n        - [ ] ‸")
    }

    func test_tabIndentedItem_keepsItsTab() {
        assertReturn("\t- item‸", "\t- item\n\t- ‸")
    }

    // MARK: - Position in the text

    func test_itemInTheMiddleOfTheText_insertsBelowItOnly() {
        assertReturn("- a\n- b‸\n- c", "- a\n- b\n- ‸\n- c")
    }

    func test_lastLineAfterOtherText() {
        assertReturn("intro\n3. three‸", "intro\n3. three\n4. ‸")
    }

    func test_itemWithEmojiBeforeTheCaret_countsUTF16() {
        assertReturn("- 😀 party‸", "- 😀 party\n- ‸")
    }

    func test_continuingIsAnInsertionAtTheCaret() {
        let edit = Editing.newline(in: "- item" as NSString, selection: r(6, 0))
        XCTAssertEqual(edit, TextEdit(range: r(6, 0), replacement: "\n- ", selection: r(9, 0)))
    }

    // MARK: - Ending a list

    func test_emptyDashItem_clearsTheLine() {
        assertReturn("- ‸", "‸")
    }

    func test_emptyBulletItem_clearsTheLine() {
        assertReturn("• ‸", "‸")
    }

    func test_emptyNumberedItem_clearsTheLine() {
        assertReturn("1. ‸", "‸")
    }

    func test_emptyCheckboxItem_clearsTheLine() {
        assertReturn("- [ ] ‸", "‸")
        assertReturn("[ ] ‸", "‸")
        assertReturn("- [ ]‸", "‸")
        assertReturn("[x] ‸", "‸")
    }

    func test_emptyIndentedItem_clearsTheLine() {
        assertReturn("    - ‸", "‸")
    }

    func test_emptyItemAfterOthers_clearsOnlyItsOwnLine() {
        assertReturn("- a\n- ‸", "- a\n‸")
        assertReturn("- a\n- ‸\nafter", "- a\n‸\nafter")
        assertReturn("1. a\n2. ‸", "1. a\n‸")
    }

    func test_clearingReplacesExactlyTheLine() {
        let edit = Editing.newline(in: "- a\n- \nafter" as NSString, selection: r(6, 0))
        XCTAssertEqual(edit, TextEdit(range: r(4, 2), replacement: "", selection: r(4, 0)))
    }

    // MARK: - Ordinary line breaks

    func test_caretMidLine_isAnOrdinaryBreak() {
        assertReturn("- it‸em", nil)
        assertReturn("- ‸item", nil)
        assertReturn("‸- item", nil)
        assertReturn("-‸ ", nil)
    }

    func test_selection_isAnOrdinaryBreak() {
        assertReturn("- «item»", nil)
        assertReturn("«- item»", nil)
        assertReturn("- a«\n- b»", nil)
    }

    func test_nonListLine_isAnOrdinaryBreak() {
        assertReturn("hello‸", nil)
        assertReturn("‸", nil)
        assertReturn("# Heading‸", nil)
        assertReturn("// - comment‸", nil)
    }

    func test_lookalikes_areOrdinaryBreaks() {
        assertReturn("-5‸", nil)
        assertReturn("---‸", nil)
        assertReturn("3.14 is pi‸", nil)
        assertReturn("1.‸", nil)
        assertReturn("1.text‸", nil)
    }

    func test_emptyLineBelowAList_isAnOrdinaryBreak() {
        assertReturn("- a\n‸", nil)
    }

    func test_caretAtEndOfAPlainLine_aboveAList_isAnOrdinaryBreak() {
        assertReturn("plain‸\n- a", nil)
    }
}
