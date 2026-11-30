import XCTest

final class MarkupTests: XCTestCase {
    /// Parses a text that must be exactly one line.
    private func only(_ text: String, file: StaticString = #filePath, line: UInt = #line) -> Markup.Line {
        let lines = Markup.parse(text)
        XCTAssertEqual(lines.count, 1, "expected a single line", file: file, line: line)
        return lines[0]
    }

    private func assertPlain(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let parsed = only(text, file: file, line: line)
        XCTAssertEqual(described(parsed.spans), [], "\(text.debugDescription) must not be styled", file: file, line: line)
        XCTAssertEqual(parsed.hang, 0, "\(text.debugDescription) must not hang", file: file, line: line)
        XCTAssertFalse(parsed.inCodeBlock, file: file, line: line)
    }

    // MARK: - Headings

    func test_oneHash_isLevel1Heading_spanningTheLineWithItsMarker() {
        let line = only("# Title")
        assertSpans(line, [span(.heading(1), 0, 7), span(.headingMarker(1), 0, 1)])
        XCTAssertEqual(line.hang, 0)
        XCTAssertFalse(line.inCodeBlock)
    }

    func test_twoHashes_isLevel2Heading() {
        assertSpans(only("## Title"), [span(.heading(2), 0, 8), span(.headingMarker(2), 0, 2)])
    }

    func test_threeHashes_isLevel3Heading() {
        assertSpans(only("### Title"), [span(.heading(3), 0, 9), span(.headingMarker(3), 0, 3)])
    }

    func test_fourHashes_isPlainText() {
        assertPlain("#### Title")
    }

    func test_hashWithoutSpace_isNotAHeading() {
        assertPlain("#hashtag")
        assertPlain("##also")
    }

    func test_indentedHash_isNotAHeading() {
        assertPlain(" # Title")
        assertPlain("    ## Title")
        assertPlain("\t# Title")
    }

    func test_hashInTheMiddleOfALine_isNotAHeading() {
        assertPlain("issue # 12")
    }

    func test_headingOnALaterLine_usesWholeTextCoordinates() {
        let lines = Markup.parse("intro\n## Two")
        XCTAssertEqual(lines.count, 2)
        assertSpans(lines[0], [])
        assertSpans(lines[1], [span(.heading(2), 6, 6), span(.headingMarker(2), 6, 2)])
    }

    func test_inlineStylingInsideAHeading() {
        //                 0123456789012345 6
        let line = only("# Hello **world**")
        assertSpans(line, [
            span(.heading(1), 0, 17), span(.headingMarker(1), 0, 1),
            span(.marker, 8, 2), span(.bold, 10, 5), span(.marker, 15, 2),
        ])
    }

    // MARK: - Comments

    func test_doubleSlashLine_isAComment_spanningTheWholeLine() {
        assertSpans(only("// note to self"), [span(.comment, 0, 15)])
    }

    func test_bareDoubleSlash_isAComment() {
        assertSpans(only("//"), [span(.comment, 0, 2)])
    }

    func test_indentedDoubleSlash_isAComment_spanningTheWholeLine() {
        assertSpans(only("    // note"), [span(.comment, 0, 11)])
        assertSpans(only("\t// note"), [span(.comment, 0, 8)])
    }

    func test_doubleSlashAfterText_isNotAComment() {
        assertPlain("see http://example.com")
        assertPlain("code // trailing")
    }

    func test_singleSlash_isNotAComment() {
        assertPlain("/ not a comment")
    }

    func test_commentText_isNotStyledInline() {
        assertSpans(only("// **bold** and `code`"), [span(.comment, 0, 22)])
    }

    func test_commentOnALaterLine_usesWholeTextCoordinates() {
        let lines = Markup.parse("a\n// b")
        assertSpans(lines[1], [span(.comment, 2, 4)])
    }

    // MARK: - Inline styles

    func test_bold() {
        assertSpans(only("**bold**"), [span(.marker, 0, 2), span(.bold, 2, 4), span(.marker, 6, 2)])
    }

    func test_italic() {
        assertSpans(only("*it*"), [span(.marker, 0, 1), span(.italic, 1, 2), span(.marker, 3, 1)])
    }

    func test_tripleStars_areBoldAndItalic() {
        assertSpans(only("***both***"), [
            span(.marker, 0, 3), span(.bold, 3, 4), span(.italic, 3, 4), span(.marker, 7, 3),
        ])
    }

    func test_strike() {
        assertSpans(only("~~gone~~"), [span(.marker, 0, 2), span(.strike, 2, 4), span(.marker, 6, 2)])
    }

    func test_underline() {
        assertSpans(only("__under__"), [span(.marker, 0, 2), span(.underline, 2, 5), span(.marker, 7, 2)])
    }

    func test_inlineCode_includesItsBackticks_whichAreMarkers() {
        assertSpans(only("`code`"), [span(.code, 0, 6), span(.marker, 0, 1), span(.marker, 5, 1)])
    }

    func test_styleInTheMiddleOfASentence() {
        assertSpans(only("a **b** c"), [span(.marker, 2, 2), span(.bold, 4, 1), span(.marker, 5, 2)])
        assertSpans(only("say `x` now"), [span(.code, 4, 3), span(.marker, 4, 1), span(.marker, 6, 1)])
    }

    func test_severalStylesOnOneLine() {
        //    0123456789012
        assertSpans(only("**a** and *b*"), [
            span(.marker, 0, 2), span(.bold, 2, 1), span(.marker, 3, 2),
            span(.marker, 10, 1), span(.italic, 11, 1), span(.marker, 12, 1),
        ])
    }

    func test_styledPhraseWithSpacesInside() {
        assertSpans(only("**two words**"), [span(.marker, 0, 2), span(.bold, 2, 9), span(.marker, 11, 2)])
    }

    func test_nestedItalicInsideBold() {
        //    0123456789012345678901
        assertSpans(only("**bold *italic* bold**"), [
            span(.marker, 0, 2), span(.bold, 2, 18), span(.marker, 20, 2),
            span(.marker, 7, 1), span(.italic, 8, 6), span(.marker, 14, 1),
        ])
    }

    func test_nestedBoldInsideItalic() {
        //    012345678901
        assertSpans(only("*a **b** c*"), [
            span(.marker, 0, 1), span(.italic, 1, 9), span(.marker, 10, 1),
            span(.marker, 3, 2), span(.bold, 5, 1), span(.marker, 6, 2),
        ])
    }

    func test_emphasisAroundInlineCode() {
        //    012345678
        assertSpans(only("*a `b` c*"), [
            span(.marker, 0, 1), span(.italic, 1, 7), span(.marker, 8, 1),
            span(.code, 3, 3), span(.marker, 3, 1), span(.marker, 5, 1),
        ])
    }

    func test_twoCodeSpansOnOneLine() {
        //    01234567890
        assertSpans(only("`a` and `b`"), [
            span(.code, 0, 3), span(.marker, 0, 1), span(.marker, 2, 1),
            span(.code, 8, 3), span(.marker, 8, 1), span(.marker, 10, 1),
        ])
    }

    func test_strikeAroundBold_combine() {
        //    012345678
        assertSpans(only("~~**a**~~"), [
            span(.marker, 0, 2), span(.strike, 2, 5), span(.marker, 7, 2),
            span(.marker, 2, 2), span(.bold, 4, 1), span(.marker, 5, 2),
        ])
    }

    func test_underlineAroundItalic_combine() {
        //    0123456
        assertSpans(only("__*a*__"), [
            span(.marker, 0, 2), span(.underline, 2, 3), span(.marker, 5, 2),
            span(.marker, 2, 1), span(.italic, 3, 1), span(.marker, 4, 1),
        ])
    }

    func test_underlineNextToPunctuation_isStyled() {
        //    0123456789
        assertSpans(only("(__note__)"), [span(.marker, 1, 2), span(.underline, 3, 4), span(.marker, 7, 2)])
    }

    /// "Underscores must sit at a word boundary": an emoji is not part of a
    /// word, so an underline may start or end right against one, exactly as
    /// it may against punctuation. (Emoji are two UTF-16 units each.)
    func test_underlineNextToAnEmoji_isStyled() {
        // 😀=0-1, __=2-3, x=4, __=5-6
        assertSpans(only("😀__x__"), [span(.marker, 2, 2), span(.underline, 4, 1), span(.marker, 5, 2)])
        // __=0-1, done=2-5, __=6-7, 🎉=8-9
        assertSpans(only("__done__🎉"), [span(.marker, 0, 2), span(.underline, 2, 4), span(.marker, 6, 2)])
    }

    func test_boldNextToAnEmoji_isStyled() {
        assertSpans(only("😀**x**🎉"), [span(.marker, 2, 2), span(.bold, 4, 1), span(.marker, 5, 2)])
    }

    func test_markerClosedInsideInlineCode_leavesTheOpenerUnstyled() {
        // The closing ** is inside the code span, so the bold never closes.
        //    0123456789
        assertSpans(only("**a `b** c`"), [span(.code, 4, 7), span(.marker, 4, 1), span(.marker, 10, 1)])
    }

    // MARK: - Things that must not be styled

    func test_arithmeticStars_areNotItalic() {
        assertPlain("2 * 3")
        assertPlain("a * b * c")
        assertPlain("2 * 3 * 4 = 24")
    }

    func test_loneStar_isNotStyled() {
        assertPlain("*")
        assertPlain("a * b")
        assertPlain("footnote *")
    }

    func test_underscoresInsideAWord_areNotUnderline() {
        assertPlain("some__var__name")
    }

    func test_singleUnderscoresAndTildes_areNotStyled() {
        assertPlain("snake_case_name")
        assertPlain("_single_")
        assertPlain("~approx~")
    }

    func test_starsInsideInlineCode_areNotStyled() {
        assertSpans(only("`a *b* c`"), [span(.code, 0, 9), span(.marker, 0, 1), span(.marker, 8, 1)])
        assertSpans(only("`**x**`"), [span(.code, 0, 7), span(.marker, 0, 1), span(.marker, 6, 1)])
    }

    func test_markerOpenedInsideInlineCode_doesNotPairWithOneOutside() {
        // The first star is inside the code span, so the second has no opener.
        assertSpans(only("`*a` b*"), [span(.code, 0, 4), span(.marker, 0, 1), span(.marker, 3, 1)])
    }

    func test_unclosedMarkers_areNotStyled() {
        assertPlain("**bold")
        assertPlain("*italic")
        assertPlain("bold**")
        assertPlain("~~strike")
        assertPlain("__under")
        assertPlain("`code")
    }

    func test_mismatchedMarkers_areNotStyled() {
        assertPlain("**bold*")
        assertPlain("*italic**")
        assertPlain("~~strike__")
    }

    func test_markersPaddedWithSpaces_areNotStyled() {
        assertPlain("** not bold **")
        assertPlain("* not italic *")
    }

    func test_markersWithNothingBetween_areNotStyled() {
        assertPlain("****")
        assertPlain("``")
        assertPlain("~~~~")
    }

    func test_emphasisDoesNotCrossLines() {
        let lines = Markup.parse("**bold\nstill**")
        XCTAssertEqual(lines.count, 2)
        assertSpans(lines[0], [])
        assertSpans(lines[1], [])
    }

    // MARK: - Fenced code blocks

    func test_fence_togglesCodeBlock_andLinesInsideHaveNoInlineSpans() {
        // 0-2 fence, 4-8 "**x**", 10-12 fence, 14-24 "after **b**"
        let lines = Markup.parse("```\n**x**\n```\nafter **b**")
        XCTAssertEqual(lines.count, 4)

        XCTAssertTrue(lines[0].inCodeBlock)
        assertSpans(lines[0], [span(.fence, 0, 3)])

        XCTAssertTrue(lines[1].inCodeBlock)
        assertSpans(lines[1], [])
        XCTAssertEqual(lines[1].range, r(4, 5))

        XCTAssertTrue(lines[2].inCodeBlock)
        assertSpans(lines[2], [span(.fence, 10, 3)])

        XCTAssertFalse(lines[3].inCodeBlock)
        assertSpans(lines[3], [span(.marker, 20, 2), span(.bold, 22, 1), span(.marker, 23, 2)])
    }

    func test_textBeforeTheFence_isOutsideTheBlock() {
        let lines = Markup.parse("**a**\n```\nb\n```")
        XCTAssertFalse(lines[0].inCodeBlock)
        assertSpans(lines[0], [span(.marker, 0, 2), span(.bold, 2, 1), span(.marker, 3, 2)])
        XCTAssertEqual(lines.map(\.inCodeBlock), [false, true, true, true])
    }

    func test_unclosedFence_runsToTheEnd() {
        let lines = Markup.parse("a\n```\nb\n# c\n- d")
        XCTAssertEqual(lines.map(\.inCodeBlock), [false, true, true, true, true])
        assertSpans(lines[2], [])
        assertSpans(lines[3], [])
        assertSpans(lines[4], [])
    }

    func test_headingsCommentsAndListsInsideABlock_areNotRecognised() {
        let lines = Markup.parse("```\n# h\n// c\n- [x] item\n```")
        XCTAssertEqual(lines.count, 5)
        for inner in lines[1...3] {
            XCTAssertTrue(inner.inCodeBlock)
            assertSpans(inner, [])
            XCTAssertEqual(inner.hang, 0)
        }
    }

    func test_fenceWithLanguageTag_opensABlock() {
        let lines = Markup.parse("```swift\nlet x = 1\n```")
        XCTAssertEqual(lines.map(\.inCodeBlock), [true, true, true])
        assertSpans(lines[0], [span(.fence, 0, 8)])
        assertSpans(lines[2], [span(.fence, 19, 3)])
    }

    func test_twoBlocks_toggleIndependently() {
        let lines = Markup.parse("```\na\n```\nb\n```\nc\n```\nd")
        XCTAssertEqual(lines.map(\.inCodeBlock), [true, true, true, false, true, true, true, false])
    }

    func test_tripleBackticksMidLine_areNotAFence() {
        let lines = Markup.parse("text ``` more\n**b**")
        XCTAssertEqual(lines.map(\.inCodeBlock), [false, false])
        XCTAssertFalse(lines[0].spans.contains { $0.kind == .fence })
        assertSpans(lines[1], [span(.marker, 14, 2), span(.bold, 16, 1), span(.marker, 17, 2)])
    }

    func test_containsFence() {
        XCTAssertTrue(Markup.containsFence(Markup.parse("a\n```\nb")))
        XCTAssertFalse(Markup.containsFence(Markup.parse("a\n`b`\nc")))
        XCTAssertFalse(Markup.containsFence(Markup.parse("")))
    }

    // MARK: - List lines

    func test_dashItem() {
        let line = only("- text")
        assertSpans(line, [span(.listMarker, 0, 1)])
        XCTAssertEqual(line.hang, 2)
    }

    func test_bulletItem_hangsUnderItsText() {
        let line = only("• text")
        XCTAssertEqual(line.hang, 2)
        // Markup.Kind.listMarker is documented as "a `-` or `12.`": a typed
        // bullet character is left in the text colour.
        assertSpans(line, [])
    }

    func test_numberedItem() {
        let line = only("1. text")
        assertSpans(line, [span(.listMarker, 0, 2)])
        XCTAssertEqual(line.hang, 3)
    }

    func test_twoDigitNumberedItem() {
        let line = only("12. text")
        assertSpans(line, [span(.listMarker, 0, 3)])
        XCTAssertEqual(line.hang, 4)
    }

    func test_uncheckedBox() {
        let line = only("[ ] text")
        assertSpans(line, [span(.checkbox(checked: false), 0, 3)])
        XCTAssertEqual(line.hang, 4)
    }

    func test_checkedBox_marksItsBodyAsCheckedText() {
        let line = only("[x] text")
        assertSpans(line, [span(.checkbox(checked: true), 0, 3), span(.checkedText, 4, 4)])
        XCTAssertEqual(line.hang, 4)
    }

    func test_uppercaseX_isChecked() {
        assertSpans(only("[X] text"), [span(.checkbox(checked: true), 0, 3), span(.checkedText, 4, 4)])
    }

    func test_emptyBrackets_areAnUncheckedBox() {
        let line = only("[] text")
        assertSpans(line, [span(.checkbox(checked: false), 0, 2)])
        XCTAssertEqual(line.hang, 3)
    }

    func test_dashUncheckedBox() {
        let line = only("- [ ] text")
        assertSpans(line, [span(.listMarker, 0, 1), span(.checkbox(checked: false), 2, 3)])
        XCTAssertEqual(line.hang, 6)
    }

    func test_dashCheckedBox_marksItsBodyAsCheckedText() {
        let line = only("- [x] text")
        assertSpans(line, [
            span(.listMarker, 0, 1), span(.checkbox(checked: true), 2, 3), span(.checkedText, 6, 4),
        ])
        XCTAssertEqual(line.hang, 6)
    }

    func test_uncheckedItem_hasNoCheckedText() {
        XCTAssertFalse(only("- [ ] text").spans.contains { $0.kind == .checkedText })
        XCTAssertFalse(only("- text").spans.contains { $0.kind == .checkedText })
    }

    func test_checkedBoxWithNoText_hasNoCheckedText() {
        assertSpans(only("[x]"), [span(.checkbox(checked: true), 0, 3)])
    }

    func test_indentedItem_hangIncludesTheIndent() {
        let line = only("    - text")
        assertSpans(line, [span(.listMarker, 4, 1)])
        XCTAssertEqual(line.hang, 6)

        let nestedBox = only("        - [ ] text")
        XCTAssertEqual(nestedBox.hang, 14)
    }

    func test_tabIndent_countsAsFourColumns() {
        XCTAssertEqual(Markup.tabColumns, 4)
        XCTAssertEqual(only("\t- text").hang, 6)
    }

    func test_inlineStylingInsideAListItem() {
        //    0123456789012
        let line = only("- some *item*")
        assertSpans(line, [
            span(.listMarker, 0, 1),
            span(.marker, 7, 1), span(.italic, 8, 4), span(.marker, 12, 1),
        ])
        XCTAssertEqual(line.hang, 2)
    }

    func test_inlineStylingInsideACheckedItem_keepsCheckedTextOverTheWholeBody() {
        //    012345678901
        let line = only("[x] **done**")
        assertSpans(line, [
            span(.checkbox(checked: true), 0, 3),
            span(.marker, 4, 2), span(.bold, 6, 4), span(.marker, 10, 2),
            span(.checkedText, 4, 8),
        ])
    }

    func test_listItemOnALaterLine_usesWholeTextCoordinates_butHangIsAColumnCount() {
        let lines = Markup.parse("x\n- [x] done")
        assertSpans(lines[1], [
            span(.listMarker, 2, 1), span(.checkbox(checked: true), 4, 3), span(.checkedText, 8, 4),
        ])
        XCTAssertEqual(lines[1].hang, 6)
    }

    func test_markerWithEmptyBody_isStillAnItem() {
        let line = only("- ")
        assertSpans(line, [span(.listMarker, 0, 1)])
        XCTAssertEqual(line.hang, 2)
    }

    func test_extraSpacesAfterAMarker_hangIsStillTheColumnOfTheText() {
        XCTAssertEqual(only("-   text").hang, 4)
        XCTAssertEqual(only("1.  text").hang, 4)
    }

    /// Same rule after a checkbox; see `ListItemTests` for the body start.
    func test_extraSpacesAfterACheckbox_hangIsStillTheColumnOfTheText() {
        XCTAssertEqual(only("[ ]  text").hang, 5)
        XCTAssertEqual(only("- [ ]  text").hang, 7)
    }

    func test_ordinaryLine_hasNoHang() {
        XCTAssertEqual(only("just text").hang, 0)
        XCTAssertEqual(only("    indented text").hang, 0)
    }

    // MARK: - Lines that look like items but are not

    func test_negativeNumber_isNotAnItem() {
        assertPlain("-5")
        assertPlain("-5 degrees")
    }

    func test_rule_isADivider_notAnItem() {
        let line = Markup.parse("---")[0]
        XCTAssertEqual(line.spans.map(\.kind), [.rule])
        XCTAssertEqual(line.hang, 0)
        XCTAssertNil(ListItem.parse("---" as NSString, line: NSRange(location: 0, length: 3)))
    }

    func test_decimalNumber_isNotAnItem() {
        assertPlain("3.14 is pi")
    }

    func test_numberDotWithoutSpace_isNotAnItem() {
        assertPlain("1.")
        assertPlain("1.text")
    }

    func test_dashAlone_isNotAnItem() {
        assertPlain("-")
    }

    func test_bracketsThatAreNotACheckbox_areNotAnItem() {
        assertPlain("[y] text")
        assertPlain("[xx] text")
        assertPlain("[x]text")
        assertPlain("[link] text")
    }

    func test_checkboxInTheMiddleOfALine_isNotACheckbox() {
        assertPlain("todo [ ] later")
        assertPlain("done [x] later")
    }

    // MARK: - Splitting into lines

    func test_emptyText_isOneEmptyLine() {
        let lines = Markup.parse("")
        XCTAssertEqual(lines, [Markup.Line(range: r(0, 0), hang: 0, inCodeBlock: false, spans: [])])
    }

    func test_singleLine() {
        XCTAssertEqual(Markup.parse("abc").map(\.range), [r(0, 3)])
    }

    func test_lineRanges_excludeTheTerminator() {
        XCTAssertEqual(Markup.parse("ab\ncd").map(\.range), [r(0, 2), r(3, 2)])
    }

    func test_trailingNewline_givesAFinalEmptyLine() {
        XCTAssertEqual(Markup.parse("a\n").map(\.range), [r(0, 1), r(2, 0)])
    }

    func test_blankLines_areLines() {
        XCTAssertEqual(Markup.parse("\n\n").map(\.range), [r(0, 0), r(1, 0), r(2, 0)])
        XCTAssertEqual(Markup.parse("a\n\nb").map(\.range), [r(0, 1), r(2, 0), r(3, 1)])
    }

    func test_crlf_isOneTerminator() {
        XCTAssertEqual(Markup.parse("a\r\nb").map(\.range), [r(0, 1), r(3, 1)])
        XCTAssertEqual(Markup.parse("a\r\n").map(\.range), [r(0, 1), r(3, 0)])
        XCTAssertEqual(Markup.parse("a\r\n\r\nb").map(\.range), [r(0, 1), r(3, 0), r(5, 1)])
    }

    func test_crlf_stylingStillFindsItsRanges() {
        let lines = Markup.parse("# h\r\n**b**")
        XCTAssertEqual(lines.count, 2)
        assertSpans(lines[0], [span(.heading(1), 0, 3), span(.headingMarker(1), 0, 1)])
        assertSpans(lines[1], [span(.marker, 5, 2), span(.bold, 7, 1), span(.marker, 8, 2)])
    }

    func test_ranges_areUTF16_withAnEmojiBeforeTheStyledText() {
        // The emoji is two UTF-16 units: 😀=0-1, space=2, **=3-4, b=5, **=6-7, \n=8.
        let lines = Markup.parse("😀 **b**\nsecond *i*")
        XCTAssertEqual(lines.count, 2)
        XCTAssertEqual(lines[0].range, r(0, 8))
        assertSpans(lines[0], [span(.marker, 3, 2), span(.bold, 5, 1), span(.marker, 6, 2)])
        XCTAssertEqual(lines[1].range, r(9, 10))
        assertSpans(lines[1], [span(.marker, 16, 1), span(.italic, 17, 1), span(.marker, 18, 1)])
    }

    func test_ranges_areUTF16_withAnEmojiInsideAListItem() {
        // -=0, space=1, 👍=2-3, space=4, `=5, ok=6-7, `=8
        let line = only("- 👍 `ok`")
        assertSpans(line, [span(.listMarker, 0, 1), span(.code, 5, 4), span(.marker, 5, 1), span(.marker, 8, 1)])
        XCTAssertEqual(line.hang, 2)
    }

    func test_stringAndNSStringEntryPoints_agree() {
        let text = "# h\n- [x] **a**\n```\ncode\n```\n😀 *b*"
        XCTAssertEqual(Markup.parse(text), Markup.parse(text as NSString))
    }

    func test_everyLineIsReported_inOrder_coveringTheText() {
        let text = "one\ntwo\r\n\nfour\n"
        let lines = Markup.parse(text)
        let ns = text as NSString
        XCTAssertEqual(lines.map { ns.substring(with: $0.range) }, ["one", "two", "", "four", ""])
    }
}
