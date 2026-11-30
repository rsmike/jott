import AppKit

extension NSColor {
    /// A colour from a theme file. Theme colours are validated when the
    /// theme loads, so the fallback only shows if that check is bypassed.
    static func hex(_ string: String) -> NSColor {
        guard let rgba = RGBA(hex: string) else { return .systemPink }
        return NSColor(srgbRed: rgba.red, green: rgba.green, blue: rgba.blue, alpha: rgba.alpha)
    }
}

/// A theme resolved into the colours the window and editor draw with.
struct Palette: Equatable {
    let name: String
    let isDark: Bool
    let background: NSColor
    let codeBackground: NSColor
    let text: NSColor
    let selection: NSColor
    /// Comments, markers, checked items.
    let dim: NSColor
    let caret: NSColor
    let heading1: NSColor
    let heading2: NSColor
    let heading3: NSColor
    let checkbox: NSColor
    let checkedCheckbox: NSColor
    /// Quoted text: the text colour, held back a little.
    let quote: NSColor
    /// A link while Cmd is held over it: the theme's heading blue.
    let link: NSColor
    /// The paper pattern at its three strengths.
    let gridSubtle: NSColor
    let gridClear: NSColor
    let gridBold: NSColor

    init(_ theme: Theme) {
        name = theme.name
        isDark = theme.isDarkTheme
        background = .hex(theme.background)
        codeBackground = .hex(theme.backgroundFade)
        text = .hex(theme.typeMain)
        selection = .hex(theme.typeHighlight)
        dim = .hex(theme.typeLight)
        caret = .hex(theme.accent1Main)
        heading1 = .hex(theme.accent1Main)
        heading2 = .hex(theme.accent1Secondary)
        heading3 = .hex(theme.accent1Tertiary)
        checkbox = .hex(theme.accent2Main)
        checkedCheckbox = .hex(theme.accent2Secondary)
        quote = NSColor.hex(theme.typeMain).withAlphaComponent(0.68)
        link = .hex(theme.accent1Main)
        gridSubtle = .hex(theme.gridSuperlight)
        gridClear = .hex(theme.gridClear ?? theme.gridSuperlight)
        gridBold = .hex(theme.gridBold ?? theme.gridClear ?? theme.gridSuperlight)
    }

    func grid(_ strength: PaperStrength) -> NSColor {
        switch strength {
        case .subtle: return gridSubtle
        case .clear: return gridClear
        case .bold: return gridBold
        }
    }

    func heading(_ level: Int) -> NSColor {
        switch level {
        case 1: return heading1
        case 2: return heading2
        default: return heading3
        }
    }
}

/// The note font in its four faces, with the metrics the editor lays out by.
struct FontSet: Equatable {
    let regular: NSFont
    let bold: NSFont
    let italic: NSFont
    let boldItalic: NSFont
    /// The family has no bold or italic cut, so the regular glyphs are
    /// thickened with a stroke or slanted instead.
    let syntheticBold: Bool
    let syntheticItalic: Bool
    /// The font's own line height.
    let naturalLineHeight: CGFloat
    /// The height every line is given.
    let lineHeight: CGFloat
    /// Lifts the glyphs to the middle of the taller line.
    let baselineOffset: CGFloat
    /// The advance of one character.
    let charWidth: CGFloat
    /// From the top of a line down to the baseline of its text.
    let baselineFromLineTop: CGFloat
    /// The height of a lowercase x, for centring marks on the text.
    let xHeight: CGFloat

    /// How much taller a line is than the font's own line height.
    static let lineHeightMultiple: CGFloat = 1.42

    init(family: String, size: CGFloat) {
        let regular = Self.regularFont(family: family, size: size)
        let bold = Self.variant(of: regular, adding: .bold)
        let italic = Self.variant(of: regular, adding: .italic)
        let boldItalic = Self.variant(of: regular, adding: [.bold, .italic])

        self.regular = regular
        self.bold = bold ?? regular
        self.italic = italic ?? regular
        self.boldItalic = boldItalic ?? bold ?? italic ?? regular
        syntheticBold = bold == nil
        syntheticItalic = italic == nil

        let natural = NSLayoutManager().defaultLineHeight(for: regular)
        naturalLineHeight = natural
        lineHeight = (natural * Self.lineHeightMultiple).rounded()
        baselineOffset = ((natural * Self.lineHeightMultiple).rounded() - natural) / 2
        charWidth = ("0" as NSString).size(withAttributes: [.font: regular]).width
        // The font's own line box is centred in the taller line, and the
        // baseline sits its descent above the bottom of that box.
        let lineHeight = (natural * Self.lineHeightMultiple).rounded()
        baselineFromLineTop = lineHeight - (lineHeight - natural) / 2 + regular.descender
        xHeight = regular.xHeight
    }

    private static func regularFont(family: String, size: CGFloat) -> NSFont {
        if !family.isEmpty,
           let font = NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: size) {
            return font
        }
        return .monospacedSystemFont(ofSize: size, weight: .regular)
    }

    /// The same family with extra traits, or nil when the family has no such
    /// cut and the descriptor quietly hands back something without them.
    private static func variant(of font: NSFont, adding traits: NSFontDescriptor.SymbolicTraits) -> NSFont? {
        let wanted = font.fontDescriptor.symbolicTraits.union(traits)
        let descriptor = font.fontDescriptor.withSymbolicTraits(wanted)
        guard let candidate = NSFont(descriptor: descriptor, size: font.pointSize),
              candidate.fontDescriptor.symbolicTraits.contains(traits)
        else { return nil }
        return candidate
    }

    /// The attributes that make a run bold, italic or both.
    func attributes(bold: Bool, italic: Bool) -> [NSAttributedString.Key: Any] {
        var attributes: [NSAttributedString.Key: Any] = [:]
        switch (bold, italic) {
        case (true, true): attributes[.font] = boldItalic
        case (true, false): attributes[.font] = self.bold
        case (false, true): attributes[.font] = self.italic
        case (false, false): attributes[.font] = regular
        }
        if bold, syntheticBold { attributes[.strokeWidth] = -3.5 }
        if italic, syntheticItalic { attributes[.obliqueness] = 0.18 }
        return attributes
    }
}

/// The monospaced font families installed on this Mac.
enum MonoFonts {
    static let families: [String] = {
        let manager = NSFontManager.shared
        let names = manager.availableFontNames(with: .fixedPitchFontMask) ?? []
        var families = Set<String>()
        for name in names {
            if let family = NSFont(name: name, size: 12)?.familyName, !family.hasPrefix(".") {
                families.insert(family)
            }
        }
        return families.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }()
}
