import XCTest

final class BarLabelTests: XCTestCase {
    private let locale = Locale(identifier: "en_US")

    private func label(
        index: Int = 2, count: Int = 12, text: String,
        selection: TextStats? = nil, message: String? = nil
    ) -> String {
        BarLabel.text(
            index: index, count: count, stats: TextStats.of(text),
            isBlank: Note(text: text).isBlank, selection: selection, message: message, locale: locale
        )
    }

    func test_aNoteWithText_showsItsPositionAndCounts() {
        XCTAssertEqual(label(text: "two words"), "3 / 12 · 2 words · 9 chars")
    }

    func test_anEmptyNote_saysNewNoteCreated_insteadOfZeroes() {
        XCTAssertEqual(label(index: 11, count: 12, text: ""), "12 / 12 · New note created")
        XCTAssertEqual(label(index: 11, count: 12, text: "  \n "), "12 / 12 · New note created")
    }

    func test_aNoteWithOnlyMarkers_isNotNew_evenWithNoWords() {
        XCTAssertEqual(label(text: "- [ ] "), "3 / 12 · 0 words · 6 chars")
    }

    func test_aSelection_takesOverTheCounts() {
        XCTAssertEqual(
            label(text: "one two three", selection: TextStats(words: 2, characters: 7)),
            "3 / 12 · 2 words · 7 chars selected"
        )
    }

    func test_aConfirmation_replacesEverything() {
        XCTAssertEqual(label(text: "", message: "Note deleted"), "Note deleted")
        XCTAssertEqual(label(text: "x", selection: .empty, message: "Sent to Apple Notes"), "Sent to Apple Notes")
    }
}

final class LinkRangeTests: XCTestCase {
    private func links(_ text: String) -> [String] {
        let ns = text as NSString
        return Links.ranges(in: ns, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0) }
    }

    func test_everyOpenableLink_isFound_inOrder() {
        XCTAssertEqual(
            links("a https://one.example b\nc me@example.com d https://two.example/x"),
            ["https://one.example", "me@example.com", "https://two.example/x"]
        )
    }

    func test_aSentenceEndingQuestionMark_isLeftOutOfTheRange() {
        XCTAssertEqual(links("seen https://example.com/x?"), ["https://example.com/x"])
    }

    func test_linksThatWouldNotOpen_areNotListed() {
        XCTAssertEqual(links("file:///etc/passwd and ftp://example.com/f"), [])
    }

    func test_plainText_hasNoLinks() {
        XCTAssertEqual(links("nothing to see here. Really."), [])
        XCTAssertEqual(links(""), [])
    }

    func test_onlyTheGivenRange_isSearched() {
        let text = "https://one.example\nhttps://two.example" as NSString
        let secondLine = NSRange(location: 20, length: 19)
        XCTAssertEqual(Links.ranges(in: text, range: secondLine), [secondLine])
    }

    func test_theRangesAgreeWithWhatAClickOpens() {
        let text = "go to example.com/page now" as NSString
        let ranges = Links.ranges(in: text, range: NSRange(location: 0, length: text.length))
        XCTAssertEqual(ranges.count, 1)
        XCTAssertNotNil(Links.url(at: ranges[0].location, in: text))
        XCTAssertNotNil(Links.url(at: NSMaxRange(ranges[0]) - 1, in: text))
        XCTAssertNil(Links.url(at: NSMaxRange(ranges[0]), in: text))
    }
}
