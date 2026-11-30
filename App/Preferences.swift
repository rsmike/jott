import AppKit
import Combine

/// The pattern drawn on the paper behind the text.
enum PaperStyle: String, CaseIterable, Identifiable {
    case none, smallGrid, largeGrid, dots, lines

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return "None"
        case .smallGrid: return "Small grid"
        case .largeGrid: return "Large grid"
        case .dots: return "Dots"
        case .lines: return "Lines"
        }
    }
}

/// How strongly the paper pattern shows.
enum PaperStrength: String, CaseIterable, Identifiable {
    case subtle, clear, bold

    var id: String { rawValue }

    var title: String { rawValue.capitalized }
}

/// Everything that can be set, kept in `UserDefaults`.
final class Preferences: ObservableObject {
    static let fontSizeRange: ClosedRange<Double> = 10...32
    static let defaultFontSize: Double = 16
    /// How opaque the paper is over the blurred desktop.
    static let opacityRange: ClosedRange<Double> = 0.4...1.0

    private enum Key {
        static let hotKeyCode = "hotKeyCode"
        static let hotKeyModifiers = "hotKeyModifiers"
        static let lightTheme = "lightTheme"
        static let darkTheme = "darkTheme"
        static let fontFamily = "fontFamily"
        static let fontSize = "fontSize"
        static let opacity = "opacity"
        /// The on/off grid switch this replaced; read once to carry an
        /// "off" over to the new setting.
        static let showsGrid = "showsGrid"
        static let paperStyle = "paperStyle"
        static let paperStrength = "paperStrength"
    }

    private let defaults: UserDefaults

    @Published var hotKey: Shortcut {
        didSet {
            defaults.set(Int(hotKey.keyCode), forKey: Key.hotKeyCode)
            defaults.set(Int(hotKey.modifiers.rawValue), forKey: Key.hotKeyModifiers)
        }
    }

    @Published var lightThemeName: String {
        didSet { defaults.set(lightThemeName, forKey: Key.lightTheme) }
    }

    @Published var darkThemeName: String {
        didSet { defaults.set(darkThemeName, forKey: Key.darkTheme) }
    }

    /// A monospaced font family, or empty for the system monospaced font.
    @Published var fontFamily: String {
        didSet { defaults.set(fontFamily, forKey: Key.fontFamily) }
    }

    @Published var fontSize: Double {
        didSet { defaults.set(fontSize, forKey: Key.fontSize) }
    }

    @Published var opacity: Double {
        didSet { defaults.set(opacity, forKey: Key.opacity) }
    }

    @Published var paperStyle: PaperStyle {
        didSet { defaults.set(paperStyle.rawValue, forKey: Key.paperStyle) }
    }

    @Published var paperStrength: PaperStrength {
        didSet { defaults.set(paperStrength.rawValue, forKey: Key.paperStrength) }
    }

    /// Set while the shortcut recorder is listening, so the registered hot
    /// key is released and can itself be pressed to re-record it.
    @Published var isRecordingHotKey = false

    /// True when the system refused the shortcut, which in practice means
    /// another app owns it. Not stored.
    @Published var hotKeyUnavailable = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        var stored: Shortcut?
        if let code = defaults.object(forKey: Key.hotKeyCode) as? Int,
           let modifiers = defaults.object(forKey: Key.hotKeyModifiers) as? Int {
            stored = Shortcut(keyCode: UInt32(code), modifiers: Shortcut.Modifiers(rawValue: UInt32(modifiers)))
        }
        hotKey = stored.flatMap { $0.isUsable ? $0 : nil } ?? .standard
        lightThemeName = defaults.string(forKey: Key.lightTheme) ?? Theme.vancouver.name
        darkThemeName = defaults.string(forKey: Key.darkTheme) ?? Theme.tokyoDrift.name
        fontFamily = defaults.string(forKey: Key.fontFamily) ?? ""
        let size = defaults.object(forKey: Key.fontSize) as? Double ?? Self.defaultFontSize
        fontSize = min(max(size, Self.fontSizeRange.lowerBound), Self.fontSizeRange.upperBound)
        let storedOpacity = defaults.object(forKey: Key.opacity) as? Double ?? 0.8
        opacity = min(max(storedOpacity, Self.opacityRange.lowerBound), Self.opacityRange.upperBound)
        if let stored = defaults.string(forKey: Key.paperStyle), let style = PaperStyle(rawValue: stored) {
            paperStyle = style
        } else {
            paperStyle = (defaults.object(forKey: Key.showsGrid) as? Bool ?? true) ? .smallGrid : .none
        }
        paperStrength = PaperStrength(rawValue: defaults.string(forKey: Key.paperStrength) ?? "") ?? .subtle
    }

    /// The real preferences, or a throwaway domain when the app is pointed
    /// at a scratch data folder, so a trial run changes nothing of the user's.
    static func makeDefaults() -> UserDefaults {
        guard NoteStore.isUsingOverrideDirectory else { return .standard }
        let name = "app.jott.Jott.scratch"
        let scratch = UserDefaults(suiteName: name) ?? .standard
        scratch.removePersistentDomain(forName: name)
        return scratch
    }

    func changeFontSize(by delta: Double) {
        fontSize = min(max((fontSize + delta).rounded(), Self.fontSizeRange.lowerBound), Self.fontSizeRange.upperBound)
    }
}
