import Foundation

/// The counts shown in the bar.
struct TextStats: Equatable {
    var words: Int
    var characters: Int

    static let empty = TextStats(words: 0, characters: 0)

    /// Words are runs of non-whitespace holding at least one letter or digit,
    /// so Markdown markers (`#`, `-`, `[ ]`) are not counted as words. A
    /// checked box, `[x]`, is a marker too and is not counted either.
    /// Characters are counted as written symbols, so an emoji or a letter
    /// with an accent is one. Spaces count; line breaks do not.
    static func of(_ text: String) -> TextStats {
        var words = 0
        var characters = 0
        var inToken = false
        var tokenHasWordCharacter = false
        // How far the current token has matched "[x]": 0 nothing yet, then
        // 1, 2, 3 for each character in turn, or -1 once it cannot be one.
        var checkboxProgress = 0

        func endToken() {
            if inToken, tokenHasWordCharacter, checkboxProgress != 3 { words += 1 }
            inToken = false
            tokenHasWordCharacter = false
            checkboxProgress = 0
        }

        for character in text {
            if character.isNewline {
                endToken()
                continue
            }
            characters += 1
            if character.isWhitespace {
                endToken()
                continue
            }
            inToken = true
            if character.isLetter || character.isNumber { tokenHasWordCharacter = true }
            switch (checkboxProgress, character) {
            case (0, "["): checkboxProgress = 1
            case (1, "x"), (1, "X"): checkboxProgress = 2
            case (2, "]"): checkboxProgress = 3
            default: checkboxProgress = -1
            }
        }
        endToken()
        return TextStats(words: words, characters: characters)
    }

    /// "214 words · 1,302 chars"
    func summary(locale: Locale = .current) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = locale
        func count(_ value: Int, _ singular: String) -> String {
            let number = formatter.string(from: NSNumber(value: value)) ?? String(value)
            return "\(number) \(singular)\(value == 1 ? "" : "s")"
        }
        return "\(count(words, "word")) · \(count(characters, "char"))"
    }
}
