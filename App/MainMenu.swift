import AppKit

/// The main menu. Jott has no Dock icon, so the menu bar is never shown, but
/// the menu is still where every keyboard shortcut is defined: the note
/// panel hands its key presses here (see `NotePanel.performKeyEquivalent`).
enum MainMenu {
    static func build(target: AppDelegate) -> NSMenu {
        let main = NSMenu()
        main.addItem(submenu("Jott", [
            item("About Jott", #selector(NSApplication.orderFrontStandardAboutPanel(_:)), ""),
            .separator(),
            item("Settings…", #selector(AppDelegate.showSettings(_:)), ",", target: target),
            .separator(),
            item("Quit Jott", #selector(AppDelegate.confirmQuit(_:)), "q", target: target),
        ]))
        main.addItem(submenu("File", [
            item("New Note", #selector(AppDelegate.newNote(_:)), "n", target: target),
            item("Delete Note", #selector(AppDelegate.deleteNote(_:)), "d", target: target),
            .separator(),
            item("Previous Note", #selector(AppDelegate.previousNote(_:)), "[", target: target),
            item("Next Note", #selector(AppDelegate.nextNote(_:)), "]", target: target),
            .separator(),
            item("Send to Apple Notes", #selector(AppDelegate.sendToAppleNotes(_:)), "s", target: target),
            .separator(),
            item("Hide", #selector(AppDelegate.closeFrontWindow(_:)), "w", target: target),
        ]))
        main.addItem(submenu("Edit", [
            item("Undo", #selector(AppDelegate.undo(_:)), "z", target: target),
            item("Redo", #selector(AppDelegate.redo(_:)), "z", [.command, .shift], target: target),
            .separator(),
            item("Cut", #selector(NSText.cut(_:)), "x"),
            item("Copy", #selector(NSText.copy(_:)), "c"),
            item("Paste", #selector(NSText.paste(_:)), "v"),
            item("Select All", #selector(NSText.selectAll(_:)), "a"),
            .separator(),
            findSubmenu(),
        ]))

        let biggerAlias = item("Bigger", #selector(AppDelegate.biggerText(_:)), "=", target: target)
        biggerAlias.isHidden = true
        biggerAlias.allowsKeyEquivalentWhenHidden = true
        main.addItem(submenu("Format", [
            item("Bold", #selector(AppDelegate.toggleBold(_:)), "b", target: target),
            item("Italic", #selector(AppDelegate.toggleItalic(_:)), "i", target: target),
            item("Underline", #selector(AppDelegate.toggleUnderline(_:)), "u", target: target),
            item("Comment", #selector(AppDelegate.toggleComment(_:)), "/", target: target),
            .separator(),
            // Shift+Cmd+Up/Down. These replace the text view's "select to the
            // start/end of the note" on the same keys.
            item("Move Line Up", #selector(AppDelegate.moveLineUp(_:)),
                 String(UnicodeScalar(NSUpArrowFunctionKey)!), [.command, .shift], target: target),
            item("Move Line Down", #selector(AppDelegate.moveLineDown(_:)),
                 String(UnicodeScalar(NSDownArrowFunctionKey)!), [.command, .shift], target: target),
            .separator(),
            item("Bigger", #selector(AppDelegate.biggerText(_:)), "+", target: target),
            biggerAlias,
            item("Smaller", #selector(AppDelegate.smallerText(_:)), "-", target: target),
        ]))
        return main
    }

    private static func item(
        _ title: String,
        _ action: Selector,
        _ key: String,
        _ modifiers: NSEvent.ModifierFlags = [.command],
        target: AnyObject? = nil
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        item.target = target
        return item
    }

    private static func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let holder = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let menu = NSMenu(title: title)
        items.forEach(menu.addItem)
        holder.submenu = menu
        return holder
    }

    /// The text view's own find bar, driven through the responder chain.
    /// NSTextView reads which find action is meant from the item's tag.
    private static func findSubmenu() -> NSMenuItem {
        func finder(
            _ title: String,
            _ action: NSTextFinder.Action,
            _ key: String,
            _ modifiers: NSEvent.ModifierFlags = [.command]
        ) -> NSMenuItem {
            let item = item(title, #selector(NSTextView.performTextFinderAction(_:)), key, modifiers)
            item.tag = action.rawValue
            return item
        }
        return submenu("Find", [
            finder("Find…", .showFindInterface, "f"),
            finder("Find and Replace…", .showReplaceInterface, "f", [.command, .option]),
            finder("Find Next", .nextMatch, "g"),
            finder("Find Previous", .previousMatch, "g", [.command, .shift]),
            finder("Use Selection for Find", .setSearchString, "e"),
        ])
    }
}
