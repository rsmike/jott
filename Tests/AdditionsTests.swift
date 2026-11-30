import XCTest

/// Moving lines, links under a click, quotes and dividers.
final class MoveLinesTests: XCTestCase {
    private func move(_ text: String, _ selection: NSRange, up: Bool) -> (text: String, selection: NSRange)? {
        let ns = text as NSString
        guard let edit = Editing.moveLines(in: ns, selection: selection, up: up) else { return nil }
        return (ns.replacingCharacters(in: edit.range, with: edit.replacement), edit.selection)
    }

    private func caret(_ location: Int) -> NSRange { NSRange(location: location, length: 0) }

    func test_movingALineDown_swapsItWithTheNext_andTheCaretFollows() {
        let result = move("one\ntwo\nthree", caret(1), up: false)
        XCTAssertEqual(result?.text, "two\none\nthree")
        XCTAssertEqual(result?.selection, caret(5))
    }

    func test_movingALineUp_swapsItWithThePrevious_andTheCaretFollows() {
        let result = move("one\ntwo\nthree", caret(5), up: true)
        XCTAssertEqual(result?.text, "two\none\nthree")
        XCTAssertEqual(result?.selection, caret(1))
    }

    func test_theLastLine_movesUp_withoutGainingOrLosingALineBreak() {
        let result = move("one\ntwo", caret(6), up: true)
        XCTAssertEqual(result?.text, "two\none")
        XCTAssertEqual(result?.selection, caret(2))
    }

    func test_aLineMovesDownIntoTheLastPlace_withoutGainingOrLosingALineBreak() {
        let result = move("one\ntwo", caret(0), up: false)
        XCTAssertEqual(result?.text, "two\none")
        XCTAssertEqual(result?.selection, caret(4))
    }

    func test_thereIsNowhereToGo_atTheTopAndTheBottom() {
        XCTAssertNil(move("one\ntwo", caret(0), up: true))
        XCTAssertNil(move("one\ntwo", caret(5), up: false))
        XCTAssertNil(move("only", caret(2), up: true))
        XCTAssertNil(move("only", caret(2), up: false))
        XCTAssertNil(move("", caret(0), up: true))
    }

    func test_aSelectionAcrossLines_movesThemTogether_andStaysSelected() {
        // "two" and "three" selected from the w to the h.
        let result = move("one\ntwo\nthree\nfour", NSRange(location: 5, length: 5), up: true)
        XCTAssertEqual(result?.text, "two\nthree\none\nfour")
        XCTAssertEqual(result?.selection, NSRange(location: 1, length: 5))

        let down = move("one\ntwo\nthree\nfour", NSRange(location: 5, length: 5), up: false)
        XCTAssertEqual(down?.text, "one\nfour\ntwo\nthree")
        XCTAssertEqual(down?.selection, NSRange(location: 10, length: 5))
    }

    func test_movingUpThenDown_restoresTheText() {
        let original = "- a\n- b\n- c\n"
        let up = move(original, caret(5), up: true)
        XCTAssertEqual(up?.text, "- b\n- a\n- c\n")
        let back = move(up!.text, up!.selection, up: false)
        XCTAssertEqual(back?.text, original)
        XCTAssertEqual(back?.selection, caret(5))
    }

    func test_windowsLineBreaks_areKeptWhole() {
        let result = move("one\r\ntwo\r\nthree", caret(0), up: false)
        XCTAssertEqual(result?.text, "two\r\none\r\nthree")
    }

    func test_aLineAboveATrailingEmptyLine_canMoveBelowIt() {
        let result = move("one\ntwo\n", caret(4), up: false)
        XCTAssertEqual(result?.text, "one\n\ntwo")
    }
}

final class LinksTests: XCTestCase {
    private func url(_ text: String, at needle: String) -> String? {
        let ns = text as NSString
        let location = ns.range(of: needle).location
        XCTAssertNotEqual(location, NSNotFound)
        return Links.url(at: location, in: ns)?.absoluteString
    }

    func test_aFullURL_isFoundAnywhereInsideIt() {
        let text = "see https://example.com/path?q=1 for more"
        XCTAssertEqual(url(text, at: "https"), "https://example.com/path?q=1")
        XCTAssertEqual(url(text, at: "path"), "https://example.com/path?q=1")
    }

    func test_textAroundALink_isNotALink() {
        let text = "see https://example.com for more"
        XCTAssertNil(url(text, at: "see"))
        XCTAssertNil(url(text, at: "more"))
    }

    func test_aBareDomain_opensAsAWebLink_andAnAddressAsMail() {
        // Which of http and https a bare domain gets is the system's choice.
        let bare = url("go to example.com now", at: "example")
        XCTAssertTrue(["http://example.com", "https://example.com"].contains(bare ?? ""), bare ?? "nil")
        XCTAssertEqual(url("write to me@example.com", at: "me@"), "mailto:me@example.com")
    }

    func test_aQuestionMarkEndingTheSentence_isNotPartOfTheLink() {
        XCTAssertEqual(url("did you see https://example.com/x?", at: "https"), "https://example.com/x")
    }

    func test_otherSchemes_areNeverOpened() {
        XCTAssertNil(url("file:///etc/passwd", at: "file"))
        XCTAssertNil(url("ftp://example.com/file", at: "ftp"))
    }

    func test_outOfRange_isNil() {
        XCTAssertNil(Links.url(at: -1, in: "https://example.com"))
        XCTAssertNil(Links.url(at: 99, in: "https://example.com"))
        XCTAssertNil(Links.url(at: 0, in: ""))
    }

    func test_onlyTheClickedLine_isSearched() {
        let text = "first https://one.example\nsecond https://two.example"
        XCTAssertEqual(url(text, at: "two"), "https://two.example")
    }
}

final class QuoteAndRuleTests: XCTestCase {
    private func kinds(_ text: String) -> [Markup.Kind] {
        Markup.parse(text)[0].spans.map(\.kind)
    }

    func test_aQuoteLine_isAQuote_withItsMarkerDimmed_andHangsUnderItsText() {
        let line = Markup.parse("> quoted text")[0]
        XCTAssertEqual(line.spans.first, Markup.Span(range: NSRange(location: 0, length: 13), kind: .quote))
        XCTAssertTrue(line.spans.contains(Markup.Span(range: NSRange(location: 0, length: 1), kind: .marker)))
        XCTAssertEqual(line.hang, 2)
    }

    func test_aQuote_canBeIndented_andEmpty() {
        XCTAssertEqual(Markup.parse("  > x")[0].hang, 4)
        XCTAssertTrue(kinds(">").contains(.quote))
    }

    func test_inlineStyling_worksInsideAQuote() {
        XCTAssertTrue(kinds("> some **bold** words").contains(.bold))
    }

    func test_aGreaterThanSign_withoutASpace_isNotAQuote() {
        XCTAssertFalse(kinds(">text").contains(.quote))
        XCTAssertFalse(kinds("a > b").contains(.quote))
        XCTAssertFalse(kinds("->").contains(.quote))
    }

    func test_threeOrMoreDashes_areADivider() {
        XCTAssertEqual(kinds("---"), [.rule])
        XCTAssertEqual(kinds("-----"), [.rule])
        XCTAssertEqual(kinds("  ---  "), [.rule])
    }

    func test_otherDashLines_areNotDividers() {
        XCTAssertFalse(kinds("--").contains(.rule))
        XCTAssertFalse(kinds("--- text").contains(.rule))
        XCTAssertFalse(kinds("- - -").contains(.rule))
        XCTAssertFalse(kinds("---x").contains(.rule))
    }

    func test_quotesAndDividers_areOrdinaryTextInsideACodeBlock() {
        let lines = Markup.parse("```\n> not a quote\n---\n```")
        XCTAssertTrue(lines[1].spans.isEmpty)
        XCTAssertTrue(lines[2].spans.isEmpty)
    }

    func test_aCommentWins_overAQuote() {
        XCTAssertEqual(kinds("// > not a quote"), [.comment])
    }
}

final class ThemeGridStrengthTests: XCTestCase {
    func test_builtInThemes_carryAllThreeGridStrengths() {
        for theme in Theme.builtIn {
            XCTAssertNotNil(theme.gridClear, theme.name)
            XCTAssertNotNil(theme.gridBold, theme.name)
            XCTAssertTrue(theme.isValid, theme.name)
        }
    }

    func test_aThemeFile_withoutTheStrongerGridColours_stillLoads() throws {
        let json = """
        {"name":"Plain","isDarkTheme":false,"background":"#FFFFFF","backgroundFade":"#EEEEEE",
         "typeMain":"#111111","typeHighlight":"#FFEEAA","typeLight":"#999999","accent1Main":"#003366",
         "accent1Secondary":"#006666","accent1Tertiary":"#336655","accent2Main":"#AA44EE",
         "accent2Secondary":"#AA44EE80","gridSuperlight":"#DDEEFF"}
        """
        let theme = try JSONDecoder().decode(Theme.self, from: Data(json.utf8))
        XCTAssertTrue(theme.isValid)
        XCTAssertNil(theme.gridClear)
    }

    func test_aBadStrongerGridColour_makesTheThemeInvalid() {
        var theme = Theme.vancouver
        theme.gridBold = "not a colour"
        XCTAssertFalse(theme.isValid)
    }
}
