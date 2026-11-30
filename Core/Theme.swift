import Foundation

/// A colour as written in a theme file: `#RRGGBB` or `#RRGGBBAA`.
struct RGBA: Equatable {
    var red: Double
    var green: Double
    var blue: Double
    var alpha: Double

    init?(hex: String) {
        var digits = hex.trimmingCharacters(in: .whitespaces)
        if digits.hasPrefix("#") { digits.removeFirst() }
        guard digits.count == 6 || digits.count == 8, digits.allSatisfy(\.isHexDigit),
              let value = UInt64(digits, radix: 16)
        else { return nil }
        if digits.count == 8 {
            red = Double((value >> 24) & 0xFF) / 255
            green = Double((value >> 16) & 0xFF) / 255
            blue = Double((value >> 8) & 0xFF) / 255
            alpha = Double(value & 0xFF) / 255
        } else {
            red = Double((value >> 16) & 0xFF) / 255
            green = Double((value >> 8) & 0xFF) / 255
            blue = Double(value & 0xFF) / 255
            alpha = 1
        }
    }
}

/// A colour theme, as stored in a JSON theme file. Only the keys Jott draws
/// with are read; a file may carry more.
struct Theme: Equatable, Decodable, Identifiable {
    var name: String
    var isDarkTheme: Bool
    /// The paper.
    var background: String
    /// Behind inline code and code blocks.
    var backgroundFade: String
    /// Body text.
    var typeMain: String
    /// Selection.
    var typeHighlight: String
    /// Comments, markers, checked items.
    var typeLight: String
    /// Caret and level 1 headings.
    var accent1Main: String
    /// Level 2 headings.
    var accent1Secondary: String
    /// Level 3 headings.
    var accent1Tertiary: String
    /// Unchecked checkboxes.
    var accent2Main: String
    /// Checked checkboxes.
    var accent2Secondary: String
    /// The paper pattern at its three strengths. The stronger two are
    /// optional in a theme file and fall back to the faintest.
    var gridSuperlight: String
    var gridClear: String?
    var gridBold: String?

    var id: String { name }

    /// The built-in dark theme.
    static let tokyoDrift = Theme(
        name: "Tokyo Drift",
        isDarkTheme: true,
        background: "#2A2626",
        backgroundFade: "#302F2F",
        typeMain: "#EBE3DB",
        typeHighlight: "#746550",
        typeLight: "#7B7B7B",
        accent1Main: "#58C2FF",
        accent1Secondary: "#0F8C8C",
        accent1Tertiary: "#73B0B0",
        accent2Main: "#DA93FE",
        accent2Secondary: "#C14DFB80",
        gridSuperlight: "#303336",
        gridClear: "#404448",
        gridBold: "#575B5F"
    )

    /// The built-in light theme.
    static let vancouver = Theme(
        name: "Vancouver",
        isDarkTheme: false,
        background: "#FFFFFF",
        backgroundFade: "#ECECEC",
        typeMain: "#473F37",
        typeHighlight: "#FFEBCF",
        typeLight: "#B2B2B2",
        accent1Main: "#0B486B",
        accent1Secondary: "#0F8C8C",
        accent1Tertiary: "#417863",
        accent2Main: "#C14DFB",
        accent2Secondary: "#C14DFB80",
        gridSuperlight: "#D9EEFACC",
        gridClear: "#CBE1EDCC",
        gridBold: "#ABCBDDCC"
    )

    static let builtIn: [Theme] = [vancouver, tokyoDrift]

    /// Every `.json` theme in `directory` that decodes and whose colours all
    /// parse. Files that do not are skipped.
    static func load(from directory: URL) -> [Theme] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return files
            .filter { $0.pathExtension.lowercased() == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .compactMap { url in
                guard let data = try? Data(contentsOf: url),
                      let theme = try? JSONDecoder().decode(Theme.self, from: data),
                      theme.isValid
                else { return nil }
                return theme
            }
    }

    var isValid: Bool {
        !name.isEmpty && colourStrings.allSatisfy { RGBA(hex: $0) != nil }
    }

    private var colourStrings: [String] {
        [background, backgroundFade, typeMain, typeHighlight, typeLight, accent1Main,
         accent1Secondary, accent1Tertiary, accent2Main, accent2Secondary, gridSuperlight]
            + [gridClear, gridBold].compactMap { $0 }
    }

    /// Built-in themes plus the user's, user themes replacing built-ins of
    /// the same name.
    static func all(userDirectory: URL) -> [Theme] {
        var byName: [String: Theme] = [:]
        var order: [String] = []
        for theme in builtIn + load(from: userDirectory) {
            if byName[theme.name] == nil { order.append(theme.name) }
            byName[theme.name] = theme
        }
        return order.compactMap { byName[$0] }
    }
}
