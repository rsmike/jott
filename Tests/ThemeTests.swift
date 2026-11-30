import XCTest

final class ThemeTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = Scratch.newDirectoryURL()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() {
        Scratch.remove(directory)
        directory = nil
        super.tearDown()
    }

    /// The keys of a theme file, with valid colours.
    private func themeJSON(name: String, dark: Bool = false, background: String = "#101010") -> [String: Any] {
        [
            "name": name,
            "isDarkTheme": dark,
            "background": background,
            "backgroundFade": "#202020",
            "typeMain": "#303030",
            "typeHighlight": "#404040",
            "typeLight": "#505050",
            "accent1Main": "#606060",
            "accent1Secondary": "#707070",
            "accent1Tertiary": "#808080",
            "accent2Main": "#909090",
            "accent2Secondary": "#A0A0A080",
            "gridSuperlight": "#B0B0B0CC",
        ]
    }

    private func write(_ json: [String: Any], as fileName: String) throws {
        let data = try JSONSerialization.data(withJSONObject: json)
        try data.write(to: directory.appendingPathComponent(fileName))
    }

    private func write(raw: String, as fileName: String) throws {
        try Data(raw.utf8).write(to: directory.appendingPathComponent(fileName))
    }

    // MARK: - RGBA

    func test_sixDigitHex_isOpaque() throws {
        let colour = try XCTUnwrap(RGBA(hex: "#FF8000"))
        XCTAssertEqual(colour.red, 1, accuracy: 1e-9)
        XCTAssertEqual(colour.green, 128.0 / 255, accuracy: 1e-9)
        XCTAssertEqual(colour.blue, 0, accuracy: 1e-9)
        XCTAssertEqual(colour.alpha, 1, accuracy: 1e-9)
    }

    func test_eightDigitHex_endsWithAlpha() throws {
        let colour = try XCTUnwrap(RGBA(hex: "#C14DFB80"))
        XCTAssertEqual(colour.red, Double(0xC1) / 255, accuracy: 1e-9)
        XCTAssertEqual(colour.green, Double(0x4D) / 255, accuracy: 1e-9)
        XCTAssertEqual(colour.blue, Double(0xFB) / 255, accuracy: 1e-9)
        XCTAssertEqual(colour.alpha, Double(0x80) / 255, accuracy: 1e-9)
    }

    func test_eightDigitHex_fullyTransparentAndFullyOpaque() throws {
        XCTAssertEqual(try XCTUnwrap(RGBA(hex: "#12345600")).alpha, 0, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(RGBA(hex: "#123456FF")).alpha, 1, accuracy: 1e-9)
    }

    func test_blackAndWhite() throws {
        let black = try XCTUnwrap(RGBA(hex: "#000000"))
        XCTAssertEqual([black.red, black.green, black.blue, black.alpha], [0, 0, 0, 1])
        let white = try XCTUnwrap(RGBA(hex: "#FFFFFF"))
        XCTAssertEqual([white.red, white.green, white.blue, white.alpha], [1, 1, 1, 1])
    }

    func test_hexDigits_areCaseInsensitive() {
        XCTAssertEqual(RGBA(hex: "#ff8000"), RGBA(hex: "#FF8000"))
        XCTAssertEqual(RGBA(hex: "#c14dfb80"), RGBA(hex: "#C14DFB80"))
        XCTAssertNotNil(RGBA(hex: "#ff8000"))
    }

    func test_channelsAreNotSwapped() throws {
        let red = try XCTUnwrap(RGBA(hex: "#FF0000"))
        XCTAssertEqual([red.red, red.green, red.blue], [1, 0, 0])
        let green = try XCTUnwrap(RGBA(hex: "#00FF00"))
        XCTAssertEqual([green.red, green.green, green.blue], [0, 1, 0])
        let blue = try XCTUnwrap(RGBA(hex: "#0000FF"))
        XCTAssertEqual([blue.red, blue.green, blue.blue], [0, 0, 1])
        let redWithAlpha = try XCTUnwrap(RGBA(hex: "#FF000000"))
        XCTAssertEqual([redWithAlpha.red, redWithAlpha.green, redWithAlpha.blue, redWithAlpha.alpha], [1, 0, 0, 0])
    }

    func test_wrongLength_isInvalid() {
        XCTAssertNil(RGBA(hex: ""))
        XCTAssertNil(RGBA(hex: "#"))
        XCTAssertNil(RGBA(hex: "#FFF"))
        XCTAssertNil(RGBA(hex: "#FFFF"))
        XCTAssertNil(RGBA(hex: "#12345"))
        XCTAssertNil(RGBA(hex: "#1234567"))
        XCTAssertNil(RGBA(hex: "#123456789"))
    }

    func test_nonHexCharacters_areInvalid() {
        XCTAssertNil(RGBA(hex: "#GGGGGG"))
        XCTAssertNil(RGBA(hex: "#12345Z"))
        XCTAssertNil(RGBA(hex: "#FF 000"))
        XCTAssertNil(RGBA(hex: "red"))
        XCTAssertNil(RGBA(hex: "orange"))
        XCTAssertNil(RGBA(hex: "#0xFF00"))
    }

    /// Six "digits" of which the first is a sign are not a colour.
    func test_signCharacter_isInvalid() {
        XCTAssertNil(RGBA(hex: "#+12345"))
        XCTAssertNil(RGBA(hex: "#-00000"))
        XCTAssertNil(RGBA(hex: "#+1234567"))
    }

    // MARK: - Built-in themes

    func test_builtIns_areVancouverAndTokyoDrift() {
        XCTAssertEqual(Theme.builtIn.map(\.name), ["Vancouver", "Tokyo Drift"])
        XCTAssertEqual(Theme.builtIn, [Theme.vancouver, Theme.tokyoDrift])
    }

    func test_builtIns_areValid() {
        XCTAssertTrue(Theme.vancouver.isValid)
        XCTAssertTrue(Theme.tokyoDrift.isValid)
        for theme in Theme.builtIn {
            XCTAssertTrue(theme.isValid, theme.name)
        }
    }

    func test_builtIns_coverLightAndDark() {
        XCTAssertFalse(Theme.vancouver.isDarkTheme)
        XCTAssertTrue(Theme.tokyoDrift.isDarkTheme)
    }

    func test_builtIns_everyColourParses() {
        for theme in Theme.builtIn {
            let colours = [
                theme.background, theme.backgroundFade, theme.typeMain, theme.typeHighlight, theme.typeLight,
                theme.accent1Main, theme.accent1Secondary, theme.accent1Tertiary,
                theme.accent2Main, theme.accent2Secondary, theme.gridSuperlight,
            ]
            for colour in colours {
                XCTAssertNotNil(RGBA(hex: colour), "\(theme.name): \(colour)")
            }
        }
    }

    func test_themeID_isItsName() {
        XCTAssertEqual(Theme.vancouver.id, "Vancouver")
    }

    // MARK: - Validity

    func test_themeWithAnUnparseableColour_isInvalid() {
        var theme = Theme.vancouver
        theme.typeLight = "#12"
        XCTAssertFalse(theme.isValid)
    }

    func test_everyColourIsChecked() {
        let setters: [(String, (inout Theme) -> Void)] = [
            ("background", { $0.background = "nope" }),
            ("backgroundFade", { $0.backgroundFade = "nope" }),
            ("typeMain", { $0.typeMain = "nope" }),
            ("typeHighlight", { $0.typeHighlight = "nope" }),
            ("typeLight", { $0.typeLight = "nope" }),
            ("accent1Main", { $0.accent1Main = "nope" }),
            ("accent1Secondary", { $0.accent1Secondary = "nope" }),
            ("accent1Tertiary", { $0.accent1Tertiary = "nope" }),
            ("accent2Main", { $0.accent2Main = "nope" }),
            ("accent2Secondary", { $0.accent2Secondary = "nope" }),
            ("gridSuperlight", { $0.gridSuperlight = "nope" }),
        ]
        for (key, breakIt) in setters {
            var theme = Theme.tokyoDrift
            breakIt(&theme)
            XCTAssertFalse(theme.isValid, "a bad \(key) must make the theme invalid")
        }
    }

    func test_themeWithoutAName_isInvalid() {
        var theme = Theme.vancouver
        theme.name = ""
        XCTAssertFalse(theme.isValid)
    }

    // MARK: - load(from:)

    func test_load_readsAThemeFile() throws {
        try write(themeJSON(name: "Custom", dark: true, background: "#ABCDEF"), as: "custom.json")
        let themes = Theme.load(from: directory)
        XCTAssertEqual(themes.count, 1)
        let theme = try XCTUnwrap(themes.first)
        XCTAssertEqual(theme.name, "Custom")
        XCTAssertTrue(theme.isDarkTheme)
        XCTAssertEqual(theme.background, "#ABCDEF")
        XCTAssertEqual(theme.backgroundFade, "#202020")
        XCTAssertEqual(theme.typeMain, "#303030")
        XCTAssertEqual(theme.typeHighlight, "#404040")
        XCTAssertEqual(theme.typeLight, "#505050")
        XCTAssertEqual(theme.accent1Main, "#606060")
        XCTAssertEqual(theme.accent1Secondary, "#707070")
        XCTAssertEqual(theme.accent1Tertiary, "#808080")
        XCTAssertEqual(theme.accent2Main, "#909090")
        XCTAssertEqual(theme.accent2Secondary, "#A0A0A080")
        XCTAssertEqual(theme.gridSuperlight, "#B0B0B0CC")
    }

    func test_load_acceptsAFileWithExtraKeys() throws {
        var json = themeJSON(name: "Full")
        json["typeSubtle"] = "#111111"
        json["accent3Main"] = "#222222"
        json["gridBold"] = "#333333"
        json["somethingElse"] = 42
        try write(json, as: "full.json")
        XCTAssertEqual(Theme.load(from: directory).map(\.name), ["Full"])
    }

    func test_load_skipsBadFiles_andKeepsGoodOnes() throws {
        try write(themeJSON(name: "Good A"), as: "a-good.json")
        try write(raw: "{ not json", as: "b-broken.json")
        var missingKey = themeJSON(name: "Missing key")
        missingKey["typeMain"] = nil
        try write(missingKey, as: "c-missing-key.json")
        try write(themeJSON(name: "Bad colour", background: "#XYZ"), as: "d-bad-colour.json")
        try write(themeJSON(name: ""), as: "e-no-name.json")
        try write(raw: "", as: "f-empty.json")
        try write(raw: "[1, 2, 3]", as: "g-array.json")
        try write(themeJSON(name: "Good Z"), as: "z-good.json")

        XCTAssertEqual(Theme.load(from: directory).map(\.name), ["Good A", "Good Z"])
    }

    func test_load_ignoresFilesThatAreNotJSON() throws {
        try write(themeJSON(name: "As text"), as: "theme.txt")
        try write(themeJSON(name: "No extension"), as: "theme")
        try write(themeJSON(name: "Real"), as: "theme.json")
        XCTAssertEqual(Theme.load(from: directory).map(\.name), ["Real"])
    }

    func test_load_acceptsAnUppercaseExtension() throws {
        try write(themeJSON(name: "Shouty"), as: "SHOUTY.JSON")
        XCTAssertEqual(Theme.load(from: directory).map(\.name), ["Shouty"])
    }

    func test_load_ordersByFileName() throws {
        try write(themeJSON(name: "Second"), as: "b.json")
        try write(themeJSON(name: "Third"), as: "c.json")
        try write(themeJSON(name: "First"), as: "a.json")
        XCTAssertEqual(Theme.load(from: directory).map(\.name), ["First", "Second", "Third"])
    }

    func test_load_fromAnEmptyOrMissingDirectory_isEmpty() {
        XCTAssertEqual(Theme.load(from: directory), [])
        XCTAssertEqual(Theme.load(from: directory.appendingPathComponent("does-not-exist", isDirectory: true)), [])
    }

    // MARK: - all(userDirectory:)

    func test_all_withNoUserThemes_isTheBuiltIns() {
        XCTAssertEqual(Theme.all(userDirectory: directory), Theme.builtIn)
        XCTAssertEqual(
            Theme.all(userDirectory: directory.appendingPathComponent("does-not-exist", isDirectory: true)),
            Theme.builtIn
        )
    }

    func test_all_addsUserThemesAfterTheBuiltIns() throws {
        try write(themeJSON(name: "Custom"), as: "custom.json")
        XCTAssertEqual(Theme.all(userDirectory: directory).map(\.name), ["Vancouver", "Tokyo Drift", "Custom"])
    }

    func test_all_userThemeReplacesABuiltInOfTheSameName() throws {
        try write(themeJSON(name: "Vancouver", dark: false, background: "#FAFAFA"), as: "my-vancouver.json")
        let themes = Theme.all(userDirectory: directory)

        XCTAssertEqual(themes.filter { $0.name == "Vancouver" }.count, 1)
        let vancouver = try XCTUnwrap(themes.first { $0.name == "Vancouver" })
        XCTAssertEqual(vancouver.background, "#FAFAFA")
        XCTAssertNotEqual(vancouver, Theme.vancouver)
        XCTAssertEqual(themes.count, 2)
        XCTAssertTrue(themes.contains(Theme.tokyoDrift), "the other built-in is untouched")
    }

    func test_all_replacedBuiltIn_keepsItsPlaceInTheList() throws {
        try write(themeJSON(name: "Vancouver", background: "#FAFAFA"), as: "zzz.json")
        try write(themeJSON(name: "Custom"), as: "aaa.json")
        XCTAssertEqual(Theme.all(userDirectory: directory).map(\.name), ["Vancouver", "Tokyo Drift", "Custom"])
    }

    func test_all_invalidUserTheme_doesNotReplaceABuiltIn() throws {
        try write(themeJSON(name: "Tokyo Drift", dark: true, background: "not a colour"), as: "broken.json")
        XCTAssertEqual(Theme.all(userDirectory: directory), Theme.builtIn)
    }

    func test_all_twoUserThemesWithOneName_appearOnce() throws {
        try write(themeJSON(name: "Twin", background: "#111111"), as: "a.json")
        try write(themeJSON(name: "Twin", background: "#222222"), as: "b.json")
        let themes = Theme.all(userDirectory: directory)
        XCTAssertEqual(themes.map(\.name), ["Vancouver", "Tokyo Drift", "Twin"])
    }
}
