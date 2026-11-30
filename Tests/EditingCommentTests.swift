import XCTest

/// Cmd+/. `‸` is the caret, `«…»` a selection.
final class EditingCommentTests: XCTestCase {
    private func assertToggle(_ before: String, _ after: String, file: StaticString = #filePath, line: UInt = #line) {
        assertEdit(before, after, file: file, line: line) { Editing.toggleComment(in: $0, selection: $1) }
    }

    /// Only the resulting text, for cases where the selection is not the point.
    private func toggledText(_ marked: String, file: StaticString = #filePath, line: UInt = #line) -> String? {
        let (text, selection) = Marked.parse(marked, file: file, line: line)
        return Editing.toggleComment(in: text as NSString, selection: selection)?.applied(to: text)
    }

    // MARK: - One line

    func test_addsSlashSlashSpace_toAPlainLine_caretStaysWithItsText() {
        assertToggle("hel‸lo", "// hel‸lo")
        assertToggle("hello‸", "// hello‸")
    }

    func test_removesTheMarker_fromACommentLine_caretStaysWithItsText() {
        assertToggle("// hel‸lo", "hel‸lo")
        assertToggle("// hello‸", "hello‸")
    }

    func test_removesAMarkerThatHasNoSpaceAfterIt() {
        assertToggle("//hel‸lo", "hel‸lo")
    }

    func test_removesOnlyOneSpaceAfterTheMarker() {
        assertToggle("//   spaced‸", "  spaced‸")
    }

    func test_caretAtLineStart_movesWithTheText_whenAdding() {
        assertToggle("‸hello", "// ‸hello")
    }

    func test_caretAtLineStart_staysThere_whenRemoving() {
        assertToggle("‸// hello", "‸hello")
    }

    func test_caretInsideTheMarker_landsWhereTheMarkerWas_whenRemoving() {
        assertToggle("/‸/ hello", "‸hello")
        assertToggle("// ‸hello", "‸hello")
    }

    func test_onAnEmptyLine_startsAComment() {
        assertToggle("‸", "// ‸")
        assertToggle("a\n‸\nb", "a\n// ‸\nb")
        assertToggle("a\n‸", "a\n// ‸")
    }

    func test_bareMarker_isRemoved() {
        assertToggle("//‸", "‸")
        assertToggle("// ‸", "‸")
    }

    func test_onlyTheCaretLineIsTouched() {
        assertToggle("a\nb‸\nc", "a\n// b‸\nc")
        assertToggle("// a\n// b‸\n// c", "// a\nb‸\n// c")
    }

    func test_toggleTwice_restoresTextAndCaret() {
        for source in ["hel‸lo", "‸hello", "hello‸", "    inden‸ted", "a\nb‸\nc"] {
            let (text, selection) = Marked.parse(source)
            guard let first = Editing.toggleComment(in: text as NSString, selection: selection) else {
                XCTFail("declined \(source.debugDescription)")
                continue
            }
            let commented = first.applied(to: text)
            guard let second = Editing.toggleComment(in: commented as NSString, selection: first.selection) else {
                XCTFail("declined second toggle of \(source.debugDescription)")
                continue
            }
            XCTAssertEqual(Marked.render(second.applied(to: commented), second.selection), source)
        }
    }

    // MARK: - Indentation

    func test_adding_keepsIndentation_markerGoesBeforeTheText() {
        assertToggle("    hel‸lo", "    // hel‸lo")
        assertToggle("\thello‸", "\t// hello‸")
    }

    func test_removing_keepsIndentation() {
        assertToggle("    // hel‸lo", "    hel‸lo")
        assertToggle("\t//hello‸", "\thello‸")
    }

    func test_caretInTheIndentation_doesNotMove() {
        assertToggle("  ‸  hello", "  ‸  // hello")
        assertToggle("  ‸  // hello", "  ‸  hello")
    }

    func test_eachLineKeepsItsOwnIndentation() {
        XCTAssertEqual(toggledText("«a\n    b\n        c»"), "// a\n    // b\n        // c")
        XCTAssertEqual(toggledText("«// a\n    // b\n        //c»"), "a\n    b\n        c")
    }

    func test_resultIsACommentLineForMarkup() {
        let text = toggledText("    - [x] item‸")
        XCTAssertEqual(text, "    // - [x] item")
        XCTAssertEqual(Markup.parse(text ?? "").first?.spans.map(\.kind), [.comment])
    }

    // MARK: - Several lines

    func test_addsToEverySelectedLine() {
        XCTAssertEqual(toggledText("«a\nb\nc»"), "// a\n// b\n// c")
    }

    func test_removesFromEverySelectedLine_whenAllAreComments() {
        XCTAssertEqual(toggledText("«// a\n//b\n// c»"), "a\nb\nc")
    }

    func test_partialSelection_stillTogglesWholeLines() {
        XCTAssertEqual(toggledText("he«llo\nwor»ld\nuntouched"), "// hello\n// world\nuntouched")
    }

    func test_linesOutsideTheSelection_areUntouched() {
        XCTAssertEqual(toggledText("before\n«a\nb»\nafter"), "before\n// a\n// b\nafter")
        XCTAssertEqual(toggledText("// before\n«// a\n// b»\n// after"), "// before\na\nb\n// after")
    }

    func test_blankLines_areSkipped_whenAdding() {
        XCTAssertEqual(toggledText("«a\n\nb»"), "// a\n\n// b")
        XCTAssertEqual(toggledText("«a\n   \nb»"), "// a\n   \n// b")
    }

    func test_blankLines_doNotStopRemoval() {
        XCTAssertEqual(toggledText("«// a\n\n// b»"), "a\n\nb")
    }

    func test_mixedSelection_getsCommented_includingLinesThatAlreadyWere() {
        XCTAssertEqual(toggledText("«// a\nb»"), "// // a\n// b")
        XCTAssertEqual(toggledText("«a\n// b\nc»"), "// a\n// // b\n// c")
    }

    func test_selectionEndingAtTheStartOfTheNextLine_leavesThatLineAlone() {
        XCTAssertEqual(toggledText("«a\n»b"), "// a\nb")
    }

    func test_crlfLineEndings_arePreserved() {
        XCTAssertEqual(toggledText("«a\r\nb»\r\nc"), "// a\r\n// b\r\nc")
        XCTAssertEqual(toggledText("«// a\r\n// b»\r\nc"), "a\r\nb\r\nc")
    }

    // MARK: - Selection after the edit

    func test_removing_selectionStillCoversTheSameText() {
        assertToggle("«// a\n// b»", "«a\nb»")
        assertToggle("// he«llo\n// wor»ld", "he«llo\nwor»ld")
    }

    func test_adding_selectionStillCoversTheSameText() {
        assertToggle("he«llo\nwor»ld", "// he«llo\n// wor»ld")
        assertToggle("    in«dented\n    al»so", "    // in«dented\n    // al»so")
    }

    func test_adding_selectionEndStaysAtTheEndOfTheLastLine() {
        let (text, selection) = Marked.parse("«a\nb\nc»")
        let edit = Editing.toggleComment(in: text as NSString, selection: selection)
        let result = (edit?.applied(to: text) ?? "") as NSString
        XCTAssertEqual(edit.map { NSMaxRange($0.selection) }, result.length)
    }

    /// Undocumented detail, pinned as observed: a selection that began at the
    /// very start of a line begins after the inserted marker, so it still
    /// covers the text it covered rather than the new `// `.
    func test_undocumented_adding_selectionFromLineStart_beginsAfterTheNewMarker() {
        assertToggle("«a\nb\nc»", "// «a\n// b\n// c»")
        assertToggle("«// a\nb»", "// «// a\n// b»")
    }

    func test_toggleTwice_restoresTextAndSelection() {
        for source in ["«a\nb\nc»", "he«llo\nwor»ld", "«a\n\nb»", "    «x\n    y»"] {
            let (text, selection) = Marked.parse(source)
            guard let first = Editing.toggleComment(in: text as NSString, selection: selection) else {
                XCTFail("declined \(source.debugDescription)")
                continue
            }
            let commented = first.applied(to: text)
            guard let second = Editing.toggleComment(in: commented as NSString, selection: first.selection) else {
                XCTFail("declined second toggle of \(source.debugDescription)")
                continue
            }
            XCTAssertEqual(Marked.render(second.applied(to: commented), second.selection), source)
        }
    }
}
