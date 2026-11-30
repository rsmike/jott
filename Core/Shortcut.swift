import AppKit
import Carbon.HIToolbox

/// A system-wide keyboard shortcut: one key and the modifier keys held with it.
struct Shortcut: Equatable {
    /// Modifier keys, stored in the bit layout the system's hot key service takes.
    struct Modifiers: OptionSet, Equatable {
        let rawValue: UInt32

        static let command = Modifiers(rawValue: UInt32(cmdKey))
        static let shift = Modifiers(rawValue: UInt32(shiftKey))
        static let option = Modifiers(rawValue: UInt32(optionKey))
        static let control = Modifiers(rawValue: UInt32(controlKey))
    }

    /// The key's position on the keyboard (a virtual key code), which does
    /// not change with the keyboard layout.
    var keyCode: UInt32
    var modifiers: Modifiers

    /// Option+A.
    static let standard = Shortcut(keyCode: UInt32(kVK_ANSI_A), modifiers: .option)

    init(keyCode: UInt32, modifiers: Modifiers) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// The shortcut a key press amounts to.
    init(keyCode: UInt16, flags: NSEvent.ModifierFlags) {
        var modifiers: Modifiers = []
        if flags.contains(.command) { modifiers.insert(.command) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.control) { modifiers.insert(.control) }
        self.init(keyCode: UInt32(keyCode), modifiers: modifiers)
    }

    /// Whether it can serve as a global shortcut. It has to include Command,
    /// Option or Control: a key on its own, or with Shift alone, is typing,
    /// and registering it would take that key away from every app.
    var isUsable: Bool {
        !modifiers.isDisjoint(with: [.command, .option, .control])
    }

    // MARK: - Showing it

    /// For example "⌥A" or "⌃⇧⌘Space": the modifiers in the order macOS
    /// menus list them, then the key.
    var label: String {
        var text = ""
        if modifiers.contains(.control) { text += "⌃" }
        if modifiers.contains(.option) { text += "⌥" }
        if modifiers.contains(.shift) { text += "⇧" }
        if modifiers.contains(.command) { text += "⌘" }
        return text + Self.keyLabel(keyCode)
    }

    /// What is printed on the key: a symbol or name for the keys that have
    /// no character, otherwise the character the key types on the current
    /// keyboard layout, in capitals.
    static func keyLabel(_ keyCode: UInt32) -> String {
        if let name = namedKeys[Int(keyCode)] { return name }
        if let index = functionKeys.firstIndex(of: Int(keyCode)) { return "F\(index + 1)" }
        return typedCharacter(keyCode) ?? "Key \(keyCode)"
    }

    private static let namedKeys: [Int: String] = [
        kVK_Space: "Space",
        kVK_Return: "↩",
        kVK_ANSI_KeypadEnter: "⌅",
        kVK_Tab: "⇥",
        kVK_Delete: "⌫",
        kVK_ForwardDelete: "⌦",
        kVK_Escape: "⎋",
        kVK_LeftArrow: "←",
        kVK_RightArrow: "→",
        kVK_UpArrow: "↑",
        kVK_DownArrow: "↓",
        kVK_Home: "↖",
        kVK_End: "↘",
        kVK_PageUp: "⇞",
        kVK_PageDown: "⇟",
    ]

    private static let functionKeys = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
        kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
    ]

    /// Asks the keyboard layout what the key types with no modifiers held.
    private static func typedCharacter(_ keyCode: UInt32) -> String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        let layoutData = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data

        var deadKeyState: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = layoutData.withUnsafeBytes { bytes -> OSStatus in
            guard let layout = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return OSStatus(paramErr) }
            return UCKeyTranslate(
                layout, UInt16(keyCode), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysBit), &deadKeyState, characters.count, &length, &characters
            )
        }
        guard status == noErr, length > 0 else { return nil }
        let text = String(utf16CodeUnits: characters, count: length).uppercased()
        let blank = CharacterSet.whitespacesAndNewlines.union(.controlCharacters)
        return text.unicodeScalars.allSatisfy(blank.contains) ? nil : text
    }
}
