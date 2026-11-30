import XCTest

final class TextStatsTests: XCTestCase {
    private func words(_ text: String) -> Int { TextStats.of(text).words }
    private func characters(_ text: String) -> Int { TextStats.of(text).characters }

    // MARK: - Words

    func test_emptyText_hasNoWordsOrCharacters() {
        XCTAssertEqual(TextStats.of(""), TextStats(words: 0, characters: 0))
        XCTAssertEqual(TextStats.empty, TextStats(words: 0, characters: 0))
    }

    func test_wordsAreSeparatedBySpaces() {
        XCTAssertEqual(words("hello"), 1)
        XCTAssertEqual(words("hello world"), 2)
        XCTAssertEqual(words("one two three four"), 4)
    }

    func test_repeatedAndSurroundingWhitespace_doesNotAddWords() {
        XCTAssertEqual(words("  hello   world  "), 2)
        XCTAssertEqual(words("tab\tseparated"), 2)
        XCTAssertEqual(words("   "), 0)
    }

    func test_lineBreaksSeparateWords() {
        XCTAssertEqual(words("one\ntwo"), 2)
        XCTAssertEqual(words("one\r\ntwo"), 2)
        XCTAssertEqual(words("one\n\n\ntwo\n"), 2)
    }

    func test_numbersAreWords() {
        XCTAssertEqual(words("2026"), 1)
        XCTAssertEqual(words("3.14 is pi"), 3)
    }

    func test_punctuationAttachedToAWord_doesNotSplitIt() {
        XCTAssertEqual(words("well-known"), 1)
        XCTAssertEqual(words("don't stop."), 2)
        XCTAssertEqual(words("(aside)"), 1)
    }

    func test_nonLatinLetters_areWords() {
        XCTAssertEqual(words("привет мир"), 2)
        XCTAssertEqual(words("naïve café"), 2)
    }

    func test_headingHashes_areNotWords() {
        XCTAssertEqual(words("#"), 0)
        XCTAssertEqual(words("# Title"), 1)
        XCTAssertEqual(words("### Deep heading"), 2)
    }

    func test_listDashesAndBullets_areNotWords() {
        XCTAssertEqual(words("-"), 0)
        XCTAssertEqual(words("- item"), 1)
        XCTAssertEqual(words("• item"), 1)
        XCTAssertEqual(words("---"), 0)
    }

    func test_uncheckedBoxes_areNotWords() {
        XCTAssertEqual(words("[ ]"), 0)
        XCTAssertEqual(words("[]"), 0)
        XCTAssertEqual(words("[ ] task"), 1)
        XCTAssertEqual(words("- [ ] buy milk"), 2)
    }

    func test_otherBareMarkers_areNotWords() {
        XCTAssertEqual(words("//"), 0)
        XCTAssertEqual(words("// a comment"), 2)
        XCTAssertEqual(words("```"), 0)
        XCTAssertEqual(words("** ~~ __ *"), 0)
        XCTAssertEqual(words("2 * 3"), 2)
    }

    func test_markersAttachedToText_countOnceWithTheirWord() {
        XCTAssertEqual(words("**bold**"), 1)
        XCTAssertEqual(words("**two words** and `code`"), 4)
    }

    func test_emojiAlone_isNotAWord() {
        XCTAssertEqual(words("😀"), 0)
        XCTAssertEqual(words("party 🎉 time"), 2)
    }

    func test_aCheckedBox_isNotAWord() {
        XCTAssertEqual(words("[x]"), 0)
        XCTAssertEqual(words("[X]"), 0)
        XCTAssertEqual(words("[x] task"), 1)
        XCTAssertEqual(words("- [x] done task"), 2)
        // Ticking a box leaves the count where it was.
        XCTAssertEqual(words("- [ ] task"), words("- [x] task"))
    }

    func test_onlyAnExactCheckedBox_isSkipped() {
        XCTAssertEqual(words("[xy]"), 1)
        XCTAssertEqual(words("[x]y"), 1)
        XCTAssertEqual(words("a[x]"), 1)
        XCTAssertEqual(words("x"), 1)
    }

    /// Follows from "runs of non-whitespace holding at least one letter or
    /// digit": a list number such as `1.` counts as a word.
    func test_undocumented_numberMarkers_countAsWords() {
        XCTAssertEqual(words("1. first"), 2)
    }

    // MARK: - Characters

    func test_charactersIncludeSpaces() {
        XCTAssertEqual(characters("hello"), 5)
        XCTAssertEqual(characters("hello world"), 11)
        XCTAssertEqual(characters("  a  "), 5)
        XCTAssertEqual(characters("a\tb"), 3)
    }

    func test_charactersIncludeMarkers() {
        XCTAssertEqual(characters("# Title"), 7)
        XCTAssertEqual(characters("- [ ] task"), 10)
    }

    func test_charactersExcludeLineBreaks() {
        XCTAssertEqual(characters("a\nb"), 2)
        XCTAssertEqual(characters("a\n\n\nb\n"), 2)
        XCTAssertEqual(characters("\n"), 0)
    }

    func test_crlf_isALineBreak_notACharacter() {
        XCTAssertEqual(characters("a\r\nb"), 2)
        XCTAssertEqual(characters("a\rb"), 2)
    }

    func test_anEmoji_isOneCharacter() {
        XCTAssertEqual(characters("😀"), 1)
        XCTAssertEqual(characters("a😀b"), 3)
    }

    func test_compositeEmoji_areOneCharacterEach() {
        let family = "\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}" // joined with ZWJ
        let thumbsUpWithSkinTone = "\u{1F44D}\u{1F3FD}"
        let flag = "\u{1F1E8}\u{1F1E6}"
        XCTAssertEqual(characters(family), 1)
        XCTAssertEqual(characters(thumbsUpWithSkinTone), 1)
        XCTAssertEqual(characters(flag), 1)
        XCTAssertEqual(characters("a" + family + "b"), 3)
    }

    func test_anAccentedLetter_isOneCharacter_howeverItIsEncoded() {
        XCTAssertEqual(characters("\u{00E9}"), 1)        // é precomposed
        XCTAssertEqual(characters("e\u{0301}"), 1)       // e + combining acute
        XCTAssertEqual(words("cafe\u{0301}"), 1)
    }

    func test_wordsAndCharactersTogether() {
        // Words: Shopping, milk, eggs. Characters: 10 + 10 + 12, no line breaks.
        XCTAssertEqual(TextStats.of("# Shopping\n- [ ] milk\n- [x] eggs 🥚"), TextStats(words: 3, characters: 32))
    }

    // MARK: - Summary

    private let enUS = Locale(identifier: "en_US")

    func test_summary_matchesTheBarFormat() {
        XCTAssertEqual(TextStats(words: 214, characters: 1302).summary(locale: enUS), "214 words \u{00B7} 1,302 chars")
    }

    func test_summary_groupsThousandsInBothCounts() {
        XCTAssertEqual(
            TextStats(words: 12345, characters: 1234567).summary(locale: enUS),
            "12,345 words \u{00B7} 1,234,567 chars"
        )
    }

    func test_summary_usesSingularForOne() {
        XCTAssertEqual(TextStats(words: 1, characters: 1).summary(locale: enUS), "1 word \u{00B7} 1 char")
        XCTAssertEqual(TextStats(words: 1, characters: 5).summary(locale: enUS), "1 word \u{00B7} 5 chars")
        XCTAssertEqual(TextStats(words: 2, characters: 1).summary(locale: enUS), "2 words \u{00B7} 1 char")
    }

    func test_summary_usesPluralForZero() {
        XCTAssertEqual(TextStats.empty.summary(locale: enUS), "0 words \u{00B7} 0 chars")
    }

    func test_summary_usesTheLocaleGroupingSeparator() {
        XCTAssertEqual(
            TextStats(words: 214, characters: 1302).summary(locale: Locale(identifier: "de_DE")),
            "214 words \u{00B7} 1.302 chars"
        )
    }

    func test_summary_ofRealText() {
        XCTAssertEqual(TextStats.of("just one").summary(locale: enUS), "2 words \u{00B7} 8 chars")
        XCTAssertEqual(TextStats.of("a").summary(locale: enUS), "1 word \u{00B7} 1 char")
    }
}
