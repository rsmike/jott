import XCTest
import AppKit
import Carbon.HIToolbox

final class ShortcutTests: XCTestCase {
    func test_theStandardShortcut_isOptionA() {
        XCTAssertEqual(Shortcut.standard.keyCode, UInt32(kVK_ANSI_A))
        XCTAssertEqual(Shortcut.standard.modifiers, .option)
        XCTAssertTrue(Shortcut.standard.isUsable)
    }

    func test_aShortcut_needsCommandOptionOrControl() {
        let key = UInt32(kVK_ANSI_J)
        XCTAssertFalse(Shortcut(keyCode: key, modifiers: []).isUsable, "a bare key is typing")
        XCTAssertFalse(Shortcut(keyCode: key, modifiers: .shift).isUsable, "Shift alone is a capital letter")
        XCTAssertTrue(Shortcut(keyCode: key, modifiers: .command).isUsable)
        XCTAssertTrue(Shortcut(keyCode: key, modifiers: .option).isUsable)
        XCTAssertTrue(Shortcut(keyCode: key, modifiers: .control).isUsable)
        XCTAssertTrue(Shortcut(keyCode: key, modifiers: [.shift, .command]).isUsable)
    }

    func test_fromAKeyPress_takesTheFourModifiers_andNothingElse() {
        let shortcut = Shortcut(keyCode: UInt16(kVK_Space), flags: [.command, .shift, .capsLock, .numericPad, .function])
        XCTAssertEqual(shortcut.keyCode, UInt32(kVK_Space))
        XCTAssertEqual(shortcut.modifiers, [.command, .shift])

        XCTAssertEqual(Shortcut(keyCode: 0, flags: [.option, .control]).modifiers, [.option, .control])
        XCTAssertEqual(Shortcut(keyCode: 0, flags: []).modifiers, [])
    }

    func test_modifiers_useTheSystemHotKeyBits() {
        XCTAssertEqual(Shortcut.Modifiers.command.rawValue, UInt32(cmdKey))
        XCTAssertEqual(Shortcut.Modifiers.shift.rawValue, UInt32(shiftKey))
        XCTAssertEqual(Shortcut.Modifiers.option.rawValue, UInt32(optionKey))
        XCTAssertEqual(Shortcut.Modifiers.control.rawValue, UInt32(controlKey))
    }

    func test_label_listsModifiersInMenuOrder_thenTheKey() {
        let all = Shortcut(keyCode: UInt32(kVK_Space), modifiers: [.command, .shift, .option, .control])
        XCTAssertEqual(all.label, "⌃⌥⇧⌘Space")
        XCTAssertEqual(Shortcut(keyCode: UInt32(kVK_Return), modifiers: .command).label, "⌘↩")
        XCTAssertEqual(Shortcut(keyCode: UInt32(kVK_LeftArrow), modifiers: [.option, .command]).label, "⌥⌘←")
    }

    func test_keysWithoutACharacter_haveANameOrSymbol() {
        XCTAssertEqual(Shortcut.keyLabel(UInt32(kVK_Space)), "Space")
        XCTAssertEqual(Shortcut.keyLabel(UInt32(kVK_Tab)), "⇥")
        XCTAssertEqual(Shortcut.keyLabel(UInt32(kVK_Delete)), "⌫")
        XCTAssertEqual(Shortcut.keyLabel(UInt32(kVK_Escape)), "⎋")
        XCTAssertEqual(Shortcut.keyLabel(UInt32(kVK_UpArrow)), "↑")
        XCTAssertEqual(Shortcut.keyLabel(UInt32(kVK_DownArrow)), "↓")
        XCTAssertEqual(Shortcut.keyLabel(UInt32(kVK_F1)), "F1")
        XCTAssertEqual(Shortcut.keyLabel(UInt32(kVK_F12)), "F12")
        XCTAssertEqual(Shortcut.keyLabel(UInt32(kVK_F20)), "F20")
    }

    func test_aCharacterKey_isLabelledWithWhatItTypes_inCapitals() {
        // Which character depends on the keyboard layout, so only its shape
        // is checked: one visible character, not lowercase.
        let label = Shortcut.keyLabel(UInt32(kVK_ANSI_A))
        XCTAssertEqual(label.count, 1, label)
        XCTAssertEqual(label, label.uppercased())
        XCTAssertFalse(label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    func test_anUnknownKeyCode_stillGetsALabel() {
        XCTAssertFalse(Shortcut.keyLabel(0xFFFF).isEmpty)
    }

    func test_equality_isKeyAndModifiers() {
        let a = Shortcut(keyCode: 1, modifiers: .command)
        XCTAssertEqual(a, Shortcut(keyCode: 1, modifiers: .command))
        XCTAssertNotEqual(a, Shortcut(keyCode: 2, modifiers: .command))
        XCTAssertNotEqual(a, Shortcut(keyCode: 1, modifiers: .option))
    }
}
