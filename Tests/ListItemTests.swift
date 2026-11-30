import XCTest

final class ListItemTests: XCTestCase {
    /// Parses `text` as one whole line.
    private func parse(_ text: String) -> ListItem? {
        let ns = text as NSString
        return ListItem.parse(ns, line: NSRange(location: 0, length: ns.length))
    }

    private func item(
        indent: String = "",
        marker: NSRange? = nil,
        bullet: String? = nil,
        number: Int? = nil,
        checkbox: NSRange? = nil,
        isChecked: Bool = false,
        bodyStart: Int
    ) -> ListItem {
        ListItem(
            indent: indent, marker: marker, bullet: bullet, number: number,
            checkbox: checkbox, isChecked: isChecked, bodyStart: bodyStart
        )
    }

    // MARK: - Recognised shapes

    func test_dash() {
        XCTAssertEqual(parse("- text"), item(marker: r(0, 1), bullet: "-", bodyStart: 2))
    }

    func test_bullet() {
        XCTAssertEqual(parse("• text"), item(marker: r(0, 1), bullet: "•", bodyStart: 2))
    }

    func test_number() {
        XCTAssertEqual(parse("1. text"), item(marker: r(0, 2), number: 1, bodyStart: 3))
    }

    func test_multiDigitNumber_markerCoversDigitsAndDot() {
        XCTAssertEqual(parse("12. text"), item(marker: r(0, 3), number: 12, bodyStart: 4))
        XCTAssertEqual(parse("999. text"), item(marker: r(0, 4), number: 999, bodyStart: 5))
    }

    func test_uncheckedBox() {
        XCTAssertEqual(parse("[ ] text"), item(checkbox: r(0, 3), isChecked: false, bodyStart: 4))
    }

    func test_checkedBox() {
        XCTAssertEqual(parse("[x] text"), item(checkbox: r(0, 3), isChecked: true, bodyStart: 4))
    }

    func test_checkedBox_uppercase() {
        XCTAssertEqual(parse("[X] text"), item(checkbox: r(0, 3), isChecked: true, bodyStart: 4))
    }

    func test_emptyBrackets_areAnUncheckedBox() {
        XCTAssertEqual(parse("[] text"), item(checkbox: r(0, 2), isChecked: false, bodyStart: 3))
    }

    func test_dashWithUncheckedBox() {
        XCTAssertEqual(
            parse("- [ ] text"),
            item(marker: r(0, 1), bullet: "-", checkbox: r(2, 3), isChecked: false, bodyStart: 6)
        )
    }

    func test_dashWithCheckedBox() {
        XCTAssertEqual(
            parse("- [x] text"),
            item(marker: r(0, 1), bullet: "-", checkbox: r(2, 3), isChecked: true, bodyStart: 6)
        )
    }

    func test_bulletWithCheckedBox() {
        XCTAssertEqual(
            parse("• [x] text"),
            item(marker: r(0, 1), bullet: "•", checkbox: r(2, 3), isChecked: true, bodyStart: 6)
        )
    }

    func test_dashWithEmptyBrackets() {
        XCTAssertEqual(
            parse("- [] text"),
            item(marker: r(0, 1), bullet: "-", checkbox: r(2, 2), isChecked: false, bodyStart: 5)
        )
    }

    // MARK: - Indentation and position

    func test_indentWithSpaces_isKeptAsTyped() {
        XCTAssertEqual(parse("    - text"), item(indent: "    ", marker: r(4, 1), bullet: "-", bodyStart: 6))
        XCTAssertEqual(parse("  1. text"), item(indent: "  ", marker: r(2, 2), number: 1, bodyStart: 5))
        XCTAssertEqual(parse("  [x] text"), item(indent: "  ", checkbox: r(2, 3), isChecked: true, bodyStart: 6))
    }

    func test_indentWithTab_isKeptAsTyped() {
        XCTAssertEqual(parse("\t- text"), item(indent: "\t", marker: r(1, 1), bullet: "-", bodyStart: 3))
    }

    func test_rangesAreInWholeTextCoordinates() {
        // intro=0-4, \n=5, two spaces=6-7, -=8, space=9, [x]=10-12, space=13, done=14-17
        let text = "intro\n  - [x] done\nnext" as NSString
        let parsed = ListItem.parse(text, line: r(6, 12))
        XCTAssertEqual(
            parsed,
            item(indent: "  ", marker: r(8, 1), bullet: "-", checkbox: r(10, 3), isChecked: true, bodyStart: 14)
        )
    }

    func test_lineRangeLimitsTheParse_soTheNextLineIsNotRead() {
        // "-" is the last character of its line; the space test must not
        // look at the line break or beyond.
        let text = "-\n text" as NSString
        XCTAssertNil(ListItem.parse(text, line: r(0, 1)))
        let box = "[x]\nnext" as NSString
        XCTAssertEqual(ListItem.parse(box, line: r(0, 3)), item(checkbox: r(0, 3), isChecked: true, bodyStart: 3))
    }

    func test_extraSpacesAfterAMarker_bodyStartsAtTheText() {
        XCTAssertEqual(parse("-   text"), item(marker: r(0, 1), bullet: "-", bodyStart: 4))
        XCTAssertEqual(parse("1.  text"), item(marker: r(0, 2), number: 1, bodyStart: 4))
    }

    /// `bodyStart` is "where the item's own text starts", and FEATURES.md has
    /// wrapped lines "align under the item's text": extra spaces after a
    /// checkbox should be skipped just as they are after `-` and `1.`.
    func test_extraSpacesAfterACheckbox_bodyStartsAtTheText() {
        XCTAssertEqual(parse("[ ]  text")?.bodyStart, 5)
        XCTAssertEqual(parse("[x]   text")?.bodyStart, 6)
        XCTAssertEqual(parse("- [ ]  text")?.bodyStart, 7)
    }

    func test_emoji_inTheBody_doesNotMoveTheMarker() {
        XCTAssertEqual(parse("- 😀 text"), item(marker: r(0, 1), bullet: "-", bodyStart: 2))
    }

    // MARK: - Items with no text yet

    func test_markerFollowedOnlyBySpace_isAnItemWithAnEmptyBody() {
        XCTAssertEqual(parse("- "), item(marker: r(0, 1), bullet: "-", bodyStart: 2))
        XCTAssertEqual(parse("• "), item(marker: r(0, 1), bullet: "•", bodyStart: 2))
        XCTAssertEqual(parse("1. "), item(marker: r(0, 2), number: 1, bodyStart: 3))
    }

    func test_checkboxAtEndOfLine_isAnItem() {
        XCTAssertEqual(parse("[ ]"), item(checkbox: r(0, 3), isChecked: false, bodyStart: 3))
        XCTAssertEqual(parse("[x]"), item(checkbox: r(0, 3), isChecked: true, bodyStart: 3))
        XCTAssertEqual(parse("[]"), item(checkbox: r(0, 2), isChecked: false, bodyStart: 2))
        XCTAssertEqual(
            parse("- [ ]"),
            item(marker: r(0, 1), bullet: "-", checkbox: r(2, 3), isChecked: false, bodyStart: 5)
        )
    }

    func test_checkboxFollowedOnlyBySpace_bodyStartsAfterTheSpace() {
        XCTAssertEqual(parse("[ ] "), item(checkbox: r(0, 3), isChecked: false, bodyStart: 4))
        XCTAssertEqual(
            parse("- [ ] "),
            item(marker: r(0, 1), bullet: "-", checkbox: r(2, 3), isChecked: false, bodyStart: 6)
        )
    }

    // MARK: - Not items

    func test_plainText_isNotAnItem() {
        XCTAssertNil(parse("text"))
        XCTAssertNil(parse("    indented text"))
    }

    func test_emptyAndWhitespaceLines_areNotItems() {
        XCTAssertNil(parse(""))
        XCTAssertNil(parse("    "))
        XCTAssertNil(parse("\t"))
    }

    func test_dashWithoutSpace_isNotAnItem() {
        XCTAssertNil(parse("-5"))
        XCTAssertNil(parse("-5 degrees"))
        XCTAssertNil(parse("-"))
        XCTAssertNil(parse("-text"))
    }

    func test_rule_isNotAnItem() {
        XCTAssertNil(parse("---"))
        XCTAssertNil(parse("--- "))
    }

    func test_decimal_isNotAnItem() {
        XCTAssertNil(parse("3.14 is pi"))
        XCTAssertNil(parse("3.14"))
    }

    func test_numberDotWithoutSpace_isNotAnItem() {
        XCTAssertNil(parse("1."))
        XCTAssertNil(parse("1.text"))
        XCTAssertNil(parse("1"))
        XCTAssertNil(parse("1 text"))
    }

    func test_otherMarkerStyles_areNotItems() {
        XCTAssertNil(parse("* text"))
        XCTAssertNil(parse("+ text"))
        XCTAssertNil(parse("1) text"))
        XCTAssertNil(parse("a. text"))
    }

    func test_bracketsThatAreNotACheckbox_areNotItems() {
        XCTAssertNil(parse("[y] text"))
        XCTAssertNil(parse("[xx] text"))
        XCTAssertNil(parse("[  ] text"))
        XCTAssertNil(parse("[x]text"))
        XCTAssertNil(parse("[ ]text"))
        XCTAssertNil(parse("[link](url)"))
        XCTAssertNil(parse("["))
        XCTAssertNil(parse("[x"))
    }

    func test_checkboxNotAtTheStart_isNotAnItem() {
        XCTAssertNil(parse("todo [ ] later"))
        XCTAssertNil(parse("x [x] done"))
    }

    func test_dashFollowedByNonCheckboxBrackets_isAPlainDashItem() {
        XCTAssertEqual(parse("- [x]done"), item(marker: r(0, 1), bullet: "-", bodyStart: 2))
        XCTAssertEqual(parse("- [link] text"), item(marker: r(0, 1), bullet: "-", bodyStart: 2))
    }

    // MARK: - Undocumented, pinned to what the code does (see report)

    /// The doc comment shows `12.` but states no upper limit; the code stops
    /// at three digits, which keeps "2026. Was a year" ordinary text.
    func test_undocumented_fourDigitNumbers_areNotItems() {
        XCTAssertNil(parse("2026. Was a good year"))
    }

    /// `1. [ ] text` is not among the documented shapes: the brackets are
    /// part of the numbered item's text.
    func test_undocumented_numberedItemDoesNotTakeACheckbox() {
        XCTAssertEqual(parse("1. [ ] text"), item(marker: r(0, 2), number: 1, bodyStart: 3))
    }
}
