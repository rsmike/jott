import XCTest

/// Cmd+B (`**`), Cmd+I (`*`), Cmd+U (`__`). `‸` is the caret, `«…»` a selection.
final class EditingWrapTests: XCTestCase {
    private func assertWrap(_ marker: String, _ before: String, _ after: String?, file: StaticString = #filePath, line: UInt = #line) {
        assertEdit(before, after, file: file, line: line) { Editing.toggleWrap(marker, in: $0, selection: $1) }
    }

    private func assertBold(_ before: String, _ after: String?, file: StaticString = #filePath, line: UInt = #line) {
        assertWrap("**", before, after, file: file, line: line)
    }

    private func assertItalic(_ before: String, _ after: String?, file: StaticString = #filePath, line: UInt = #line) {
        assertWrap("*", before, after, file: file, line: line)
    }

    private func assertUnderline(_ before: String, _ after: String?, file: StaticString = #filePath, line: UInt = #line) {
        assertWrap("__", before, after, file: file, line: line)
    }

    // MARK: - Wrapping a selection

    func test_bold_wrapsTheSelection_andKeepsItSelected() {
        assertBold("hello «world»", "hello **«world»**")
        assertBold("«hello» world", "**«hello»** world")
    }

    func test_italic_wrapsTheSelection_andKeepsItSelected() {
        assertItalic("hello «world»", "hello *«world»*")
    }

    func test_underline_wrapsTheSelection_andKeepsItSelected() {
        assertUnderline("hello «world»", "hello __«world»__")
    }

    func test_wrap_selectionOfSeveralWords() {
        assertBold("a «b c» d", "a **«b c»** d")
    }

    func test_wrap_onALaterLine_leavesOtherLinesAlone() {
        assertBold("one\ntwo «three»\nfour", "one\ntwo **«three»**\nfour")
    }

    func test_wrap_afterAnEmoji_countsUTF16() {
        assertBold("😀 «word»", "😀 **«word»**")
    }

    func test_wrap_isASingleEditOverTheSelection() {
        XCTAssertEqual(
            Editing.toggleWrap("**", in: "hello world" as NSString, selection: r(6, 5)),
            TextEdit(range: r(6, 5), replacement: "**world**", selection: r(8, 5))
        )
    }

    // MARK: - Unwrapping, markers just outside the selection

    func test_bold_unwraps_whenMarkersSurroundTheSelection() {
        assertBold("hello **«world»**", "hello «world»")
    }

    func test_italic_unwraps_whenMarkersSurroundTheSelection() {
        assertItalic("hello *«world»*", "hello «world»")
    }

    func test_underline_unwraps_whenMarkersSurroundTheSelection() {
        assertUnderline("hello __«world»__", "hello «world»")
    }

    func test_unwrap_leavesTextAfterTheClosingMarker() {
        assertBold("**«a»** b", "«a» b")
        assertItalic("x *«a»* b", "x «a» b")
    }

    // MARK: - Unwrapping, markers inside the selection

    func test_bold_unwraps_whenTheSelectionIncludesTheMarkers() {
        assertBold("hello «**world**»", "hello «world»")
    }

    func test_italic_unwraps_whenTheSelectionIncludesTheMarkers() {
        assertItalic("hello «*world*»", "hello «world»")
    }

    func test_underline_unwraps_whenTheSelectionIncludesTheMarkers() {
        assertUnderline("hello «__world__»", "hello «world»")
    }

    // MARK: - Round trips

    func test_pressingTwice_restoresTextAndSelection() {
        for marker in ["**", "*", "__"] {
            let (text, selection) = Marked.parse("say «this» now")
            guard let first = Editing.toggleWrap(marker, in: text as NSString, selection: selection) else {
                XCTFail("declined \(marker)")
                continue
            }
            let wrapped = first.applied(to: text)
            guard let second = Editing.toggleWrap(marker, in: wrapped as NSString, selection: first.selection) else {
                XCTFail("declined second \(marker)")
                continue
            }
            XCTAssertEqual(Marked.render(second.applied(to: wrapped), second.selection), "say «this» now", marker)
        }
    }

    // MARK: - Nothing selected

    func test_bold_atACaret_insertsAnEmptyPair_caretBetween() {
        assertBold("abc‸", "abc**‸**")
        assertBold("‸", "**‸**")
        assertBold("ab‸c", "ab**‸**c")
    }

    func test_italic_atACaret_insertsAnEmptyPair_caretBetween() {
        assertItalic("abc ‸", "abc *‸*")
    }

    func test_underline_atACaret_insertsAnEmptyPair_caretBetween() {
        assertUnderline("abc ‸", "abc __‸__")
    }

    func test_bold_insideItsEmptyPair_removesIt() {
        assertBold("abc**‸**", "abc‸")
        assertBold("**‸**", "‸")
    }

    func test_italic_insideItsEmptyPair_removesIt() {
        assertItalic("abc *‸*", "abc ‸")
    }

    func test_underline_insideItsEmptyPair_removesIt() {
        assertUnderline("abc __‸__", "abc ‸")
    }

    func test_caretNextToOnlyOneMarker_insertsAPair() {
        assertBold("**‸", "****‸**")
        assertBold("‸**", "**‸****")
    }

    // MARK: - Across lines

    func test_selectionSpanningALineBreak_isDeclined() {
        assertBold("«a\nb»", nil)
        assertItalic("«a\nb»", nil)
        assertUnderline("«a\nb»", nil)
    }

    func test_selectionOfJustALineBreak_isDeclined() {
        assertBold("a«\n»b", nil)
    }

    func test_selectionSpanningACRLF_isDeclined() {
        assertBold("«a\r\nb»", nil)
    }

    func test_selectionBeyondTheText_isDeclined() {
        XCTAssertNil(Editing.toggleWrap("**", in: "abc" as NSString, selection: r(2, 5)))
    }

    // MARK: - Bold and italic stars side by side

    func test_italic_onAWordInsideBold_addsItalic_ratherThanStrippingAStarFromEachSide() {
        assertItalic("**«word»**", "***«word»***")
    }

    func test_italic_onAWordInsideBoldItalic_removesOnlyTheItalic() {
        assertItalic("***«word»***", "**«word»**")
    }

    func test_bold_onAWordInsideBoldItalic_removesOnlyTheBold() {
        assertBold("***«word»***", "*«word»*")
    }

    func test_bold_onAWordInsideItalic_addsBold() {
        assertBold("*«word»*", "***«word»***")
    }

    func test_italic_onASelectionThatIncludesBoldMarkers_addsItalicAroundThem() {
        assertItalic("«**word**»", "*«**word**»*")
    }

    func test_italic_onASelectionThatIncludesBoldItalicMarkers_removesOnlyTheItalic() {
        assertItalic("«***word***»", "«**word**»")
    }

    func test_bold_onASelectionThatIncludesBoldItalicMarkers_removesOnlyTheBold() {
        assertBold("«***word***»", "«*word*»")
    }

    func test_italic_unwrapsAnItalicWordNestedInsideBold() {
        assertItalic("**a *«b»* c**", "**a «b» c**")
    }

    func test_bold_atACaretInsideAnEmptyItalicPair_makesItBoldItalic() {
        assertBold("*‸*", "***‸***")
    }

    func test_italic_atACaretInsideAnEmptyBoldItalicPair_leavesBold() {
        assertItalic("***‸***", "**‸**")
    }

    func test_bold_atACaretInsideAnEmptyBoldItalicPair_leavesItalic() {
        assertBold("***‸***", "*‸*")
    }

    /// The caret counterpart of `**«word»**` + Cmd+I. Cmd+B then Cmd+I with
    /// nothing selected should end up bold-italic (`***‸***`): the `*` on
    /// each side of the caret is half of a `**`, not an italic pair to remove.
    func test_italic_atACaretInsideAnEmptyBoldPair_makesItBoldItalic_ratherThanStrippingAStarFromEachSide() {
        assertItalic("**‸**", "***‸***")
    }
}
