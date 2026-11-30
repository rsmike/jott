import XCTest

final class NotesModelTests: XCTestCase {
    private var directory: URL!
    private var store: NoteStore!

    /// Long enough that the debounced save never fires during a test:
    /// everything that reaches the disk does so through `flush()`.
    private let noAutosave: TimeInterval = 3600

    override func setUp() {
        super.setUp()
        directory = Scratch.newDirectoryURL()
        store = NoteStore(directory: directory)
    }

    override func tearDown() {
        Scratch.remove(directory)
        directory = nil
        store = nil
        super.tearDown()
    }

    private func freshModel() -> NotesModel {
        NotesModel(store: store, saveDelay: noAutosave)
    }

    /// A model whose notes hold `texts`, showing the note at `current`
    /// (the last one when nil). Seeded through the notes file.
    private func seeded(_ texts: [String], current: Int? = nil) -> NotesModel {
        let notes = texts.map { Note(text: $0) }
        XCTAssertTrue(store.save(NotesFile(currentID: current.map { notes[$0].id }, notes: notes)))
        return freshModel()
    }

    private func texts(_ model: NotesModel) -> [String] {
        model.notes.map(\.text)
    }

    // MARK: - Starting up

    func test_emptyDirectory_startsWithOneBlankNote() {
        let model = freshModel()
        XCTAssertEqual(model.notes.count, 1)
        XCTAssertTrue(model.current.isBlank)
        XCTAssertEqual(model.currentIndex, 0)
        XCTAssertEqual(model.stats, .empty)
        XCTAssertFalse(model.deleteUndoArmed)
    }

    func test_existingNotes_areLoadedInOrder_showingTheSavedCurrentNote() {
        let model = seeded(["one", "two", "three"], current: 1)
        XCTAssertEqual(texts(model), ["one", "two", "three"])
        XCTAssertEqual(model.currentIndex, 1)
        XCTAssertEqual(model.current.text, "two")
        XCTAssertEqual(model.stats, TextStats.of("two"))
    }

    func test_indexOfID() {
        let model = seeded(["one", "two"])
        XCTAssertEqual(model.index(of: model.notes[0].id), 0)
        XCTAssertEqual(model.index(of: model.notes[1].id), 1)
        XCTAssertNil(model.index(of: UUID()))
    }

    // MARK: - Text

    func test_updateCurrentText_changesTheNoteAndTheStats() {
        let model = freshModel()
        model.updateCurrentText("two words")
        XCTAssertEqual(model.current.text, "two words")
        XCTAssertEqual(model.stats, TextStats(words: 2, characters: 9))
        XCTAssertEqual(model.notes.count, 1)
    }

    func test_updateCurrentText_touchesOnlyTheCurrentNote_andKeepsItsID() {
        let model = seeded(["one", "two", "three"], current: 1)
        let id = model.current.id
        model.updateCurrentText("TWO")
        XCTAssertEqual(texts(model), ["one", "TWO", "three"])
        XCTAssertEqual(model.current.id, id)
        XCTAssertEqual(model.currentIndex, 1)
    }

    func test_updateCurrentText_stampsModified_onlyWhenTheTextChanges() {
        let old = Date(timeIntervalSince1970: 1_600_000_000)
        let note = Note(text: "same", created: old)
        store.save(NotesFile(currentID: note.id, notes: [note]))
        let model = freshModel()
        XCTAssertEqual(model.current.modified, old)

        model.updateCurrentText("same")
        XCTAssertEqual(model.current.modified, old, "an identical text is not a modification")

        let before = Date()
        model.updateCurrentText("different")
        XCTAssertGreaterThanOrEqual(model.current.modified, before)
        XCTAssertEqual(model.current.created, old)
    }

    // MARK: - Moving forward

    func test_goNext_inTheMiddle_movesToTheNextNote() {
        let model = seeded(["one", "two", "three"], current: 0)
        XCTAssertTrue(model.goNext())
        XCTAssertEqual(model.currentIndex, 1)
        XCTAssertEqual(model.current.text, "two")
        XCTAssertEqual(model.stats, TextStats.of("two"))
        XCTAssertEqual(texts(model), ["one", "two", "three"])
    }

    func test_goNext_pastTheLastNote_startsANewNote_whenTheCurrentOneHasText() {
        let model = seeded(["one"])
        XCTAssertTrue(model.goNext())
        XCTAssertEqual(texts(model), ["one", ""])
        XCTAssertEqual(model.currentIndex, 1)
        XCTAssertTrue(model.current.isBlank)
        XCTAssertEqual(model.stats, .empty)
    }

    func test_goNext_pastTheLastNote_doesNothing_whenTheCurrentOneIsBlank() {
        let model = freshModel()
        XCTAssertFalse(model.goNext())
        XCTAssertEqual(model.notes.count, 1)
        XCTAssertEqual(model.currentIndex, 0)
    }

    func test_goNext_onABlankLastNoteAfterOthers_doesNothing() {
        let model = seeded(["one", ""])
        XCTAssertFalse(model.goNext())
        XCTAssertEqual(texts(model), ["one", ""])
        XCTAssertEqual(model.currentIndex, 1)
    }

    func test_goNext_treatsWhitespaceOnlyTextAsBlank() {
        let model = freshModel()
        model.updateCurrentText("  \n\t ")
        XCTAssertFalse(model.goNext())
        XCTAssertEqual(model.notes.count, 1)
    }

    func test_goNext_repeatedly_neverStacksBlankNotes() {
        let model = seeded(["one"])
        XCTAssertTrue(model.goNext())
        XCTAssertFalse(model.goNext())
        XCTAssertFalse(model.goNext())
        XCTAssertEqual(texts(model), ["one", ""])
    }

    // MARK: - Moving back

    func test_goPrevious_movesToThePreviousNote() {
        let model = seeded(["one", "two", "three"], current: 2)
        XCTAssertTrue(model.goPrevious())
        XCTAssertEqual(model.currentIndex, 1)
        XCTAssertEqual(model.current.text, "two")
        XCTAssertEqual(model.stats, TextStats.of("two"))
    }

    func test_goPrevious_atTheFirstNote_doesNothing() {
        let model = seeded(["one", "two"], current: 0)
        XCTAssertFalse(model.goPrevious())
        XCTAssertEqual(model.currentIndex, 0)
        XCTAssertEqual(texts(model), ["one", "two"])
    }

    func test_goPrevious_onTheOnlyNote_doesNothing() {
        let model = freshModel()
        XCTAssertFalse(model.goPrevious())
        XCTAssertEqual(model.notes.count, 1)
    }

    func test_goPrevious_atABlankFirstNote_doesNothing_andKeepsIt() {
        let model = seeded(["", "two"], current: 0)
        XCTAssertFalse(model.goPrevious())
        XCTAssertEqual(texts(model), ["", "two"])
        XCTAssertEqual(model.currentIndex, 0)
    }

    // MARK: - Blank notes are removed when left

    func test_leavingANewBlankNoteBackwards_removesIt() {
        let model = seeded(["one"])
        XCTAssertTrue(model.goNext())
        XCTAssertEqual(model.notes.count, 2)
        XCTAssertTrue(model.goPrevious())
        XCTAssertEqual(texts(model), ["one"])
        XCTAssertEqual(model.currentIndex, 0)
        XCTAssertEqual(model.current.text, "one")
    }

    func test_leavingAnEmptiedMiddleNoteForwards_removesIt_andShowsTheNextNote() {
        let model = seeded(["one", "two", "three"], current: 1)
        model.updateCurrentText("")
        XCTAssertTrue(model.goNext())
        XCTAssertEqual(texts(model), ["one", "three"])
        XCTAssertEqual(model.current.text, "three")
        XCTAssertEqual(model.currentIndex, 1)
        XCTAssertEqual(model.stats, TextStats.of("three"))
    }

    func test_leavingAnEmptiedMiddleNoteBackwards_removesIt_andShowsThePreviousNote() {
        let model = seeded(["one", "two", "three"], current: 1)
        model.updateCurrentText("   ")
        XCTAssertTrue(model.goPrevious())
        XCTAssertEqual(texts(model), ["one", "three"])
        XCTAssertEqual(model.current.text, "one")
        XCTAssertEqual(model.currentIndex, 0)
    }

    func test_leavingAnEmptiedFirstNoteForwards_removesIt() {
        let model = seeded(["one", "two"], current: 0)
        model.updateCurrentText("")
        XCTAssertTrue(model.goNext())
        XCTAssertEqual(texts(model), ["two"])
        XCTAssertEqual(model.currentIndex, 0)
        XCTAssertEqual(model.current.text, "two")
    }

    func test_leavingANoteWithText_keepsIt() {
        let model = seeded(["one", "two"], current: 1)
        XCTAssertTrue(model.goPrevious())
        XCTAssertTrue(model.goNext())
        XCTAssertEqual(texts(model), ["one", "two"])
    }

    // MARK: - New note

    func test_newNote_addsABlankNoteAtTheEnd_andShowsIt() {
        let model = seeded(["one"])
        XCTAssertTrue(model.newNote())
        XCTAssertEqual(texts(model), ["one", ""])
        XCTAssertEqual(model.currentIndex, 1)
        XCTAssertEqual(model.stats, .empty)
    }

    func test_newNote_fromAnEarlierNote_stillGoesToTheEnd() {
        let model = seeded(["one", "two", "three"], current: 0)
        XCTAssertTrue(model.newNote())
        XCTAssertEqual(texts(model), ["one", "two", "three", ""])
        XCTAssertEqual(model.currentIndex, 3)
    }

    func test_newNote_isRefused_whileTheCurrentNoteIsBlank() {
        let model = freshModel()
        XCTAssertFalse(model.newNote())
        XCTAssertEqual(model.notes.count, 1)

        model.updateCurrentText("text")
        XCTAssertTrue(model.newNote())
        XCTAssertFalse(model.newNote())
        XCTAssertEqual(texts(model), ["text", ""])
    }

    func test_newNote_hasAFreshID() {
        let model = seeded(["one"])
        let first = model.current.id
        model.newNote()
        XCTAssertNotEqual(model.current.id, first)
        XCTAssertEqual(model.notes[0].id, first)
    }

    // MARK: - Deleting

    func test_delete_inTheMiddle_showsTheNextNote() {
        let model = seeded(["one", "two", "three"], current: 1)
        XCTAssertTrue(model.deleteCurrent())
        XCTAssertEqual(texts(model), ["one", "three"])
        XCTAssertEqual(model.current.text, "three")
        XCTAssertEqual(model.currentIndex, 1)
        XCTAssertEqual(model.stats, TextStats.of("three"))
    }

    func test_delete_theFirstNote_showsTheNextNote() {
        let model = seeded(["one", "two", "three"], current: 0)
        XCTAssertTrue(model.deleteCurrent())
        XCTAssertEqual(texts(model), ["two", "three"])
        XCTAssertEqual(model.current.text, "two")
    }

    func test_delete_theLastNote_showsThePreviousNote() {
        let model = seeded(["one", "two", "three"], current: 2)
        XCTAssertTrue(model.deleteCurrent())
        XCTAssertEqual(texts(model), ["one", "two"])
        XCTAssertEqual(model.current.text, "two")
        XCTAssertEqual(model.currentIndex, 1)
    }

    func test_delete_theOnlyNote_leavesOneBlankNote() {
        let model = seeded(["only"])
        XCTAssertTrue(model.deleteCurrent())
        XCTAssertEqual(model.notes.count, 1)
        XCTAssertTrue(model.current.isBlank)
        XCTAssertEqual(model.currentIndex, 0)
        XCTAssertEqual(model.stats, .empty)
    }

    func test_delete_theOnlyNote_whenBlank_changesNothing() {
        let model = freshModel()
        let id = model.current.id
        XCTAssertFalse(model.deleteCurrent())
        XCTAssertEqual(model.notes.count, 1)
        XCTAssertEqual(model.current.id, id)
        XCTAssertFalse(model.deleteUndoArmed)
    }

    func test_delete_aBlankNoteAmongOthers_removesIt_withNothingToUndo() {
        let model = seeded(["one", ""])
        XCTAssertTrue(model.deleteCurrent())
        XCTAssertEqual(texts(model), ["one"])
        XCTAssertEqual(model.current.text, "one")
        XCTAssertFalse(model.deleteUndoArmed)
        XCTAssertFalse(model.restoreDeleted())
        XCTAssertEqual(texts(model), ["one"])
    }

    func test_delete_armsUndo() {
        let model = seeded(["one", "two"])
        XCTAssertFalse(model.deleteUndoArmed)
        model.deleteCurrent()
        XCTAssertTrue(model.deleteUndoArmed)
    }

    // MARK: - Restoring a deleted note

    func test_restore_putsAMiddleNoteBackAtItsIndex_sameNote_andShowsIt() {
        let model = seeded(["one", "two", "three"], current: 1)
        let original = model.notes
        model.deleteCurrent()

        XCTAssertTrue(model.restoreDeleted())
        XCTAssertEqual(model.notes, original, "same ids, texts and dates, same order")
        XCTAssertEqual(model.currentIndex, 1)
        XCTAssertEqual(model.current.id, original[1].id)
        XCTAssertEqual(model.stats, TextStats.of("two"))
    }

    func test_restore_putsTheFirstNoteBackFirst() {
        let model = seeded(["one", "two", "three"], current: 0)
        let original = model.notes
        model.deleteCurrent()
        XCTAssertTrue(model.restoreDeleted())
        XCTAssertEqual(model.notes, original)
        XCTAssertEqual(model.currentIndex, 0)
    }

    func test_restore_putsTheLastNoteBackLast() {
        let model = seeded(["one", "two", "three"], current: 2)
        let original = model.notes
        model.deleteCurrent()
        XCTAssertTrue(model.restoreDeleted())
        XCTAssertEqual(model.notes, original)
        XCTAssertEqual(model.currentIndex, 2)
    }

    func test_restore_ofTheOnlyNote_replacesThePlaceholderBlank() {
        let model = seeded(["only"])
        let original = model.notes
        model.deleteCurrent()
        XCTAssertTrue(model.restoreDeleted())
        XCTAssertEqual(model.notes, original)
        XCTAssertEqual(model.currentIndex, 0)
    }

    func test_restore_withNothingDeleted_doesNothing() {
        let model = seeded(["one", "two"])
        XCTAssertFalse(model.restoreDeleted())
        XCTAssertEqual(texts(model), ["one", "two"])
    }

    func test_restore_disarmsOnceEverythingIsBack() {
        let model = seeded(["one", "two"])
        model.deleteCurrent()
        XCTAssertTrue(model.restoreDeleted())
        XCTAssertFalse(model.deleteUndoArmed)
        XCTAssertFalse(model.restoreDeleted())
        XCTAssertEqual(texts(model), ["one", "two"])
    }

    func test_editingText_disarmsUndo_soRestoreDoesNothing() {
        let model = seeded(["one", "two", "three"], current: 1)
        model.deleteCurrent()
        XCTAssertTrue(model.deleteUndoArmed)

        model.updateCurrentText("three, edited")
        XCTAssertFalse(model.deleteUndoArmed)
        XCTAssertFalse(model.restoreDeleted())
        XCTAssertEqual(texts(model), ["one", "three, edited"])
    }

    /// `deleteUndoArmed` holds "until the next text edit". Once the user has
    /// typed, the earlier deletion is past undoing, and a later delete and
    /// restore must not bring its undo window back: the second Cmd+Z here
    /// belongs to the text view.
    func test_editingText_closesTheUndoWindowForGood_evenAfterALaterDeleteAndRestore() {
        let model = seeded(["a", "b", "c"], current: 0)
        model.deleteCurrent()                    // a is gone, showing b
        model.updateCurrentText("b, edited")     // typing: a's undo window is over
        model.deleteCurrent()                    // b is gone, showing c

        XCTAssertTrue(model.restoreDeleted())    // b is back
        XCTAssertEqual(texts(model), ["b, edited", "c"])

        XCTAssertFalse(model.deleteUndoArmed, "the only deletion left was followed by a text edit")
        XCTAssertFalse(model.restoreDeleted())
        XCTAssertEqual(texts(model), ["b, edited", "c"])
    }

    /// Same rule from the other side: deleting a blank note leaves nothing
    /// to undo, so it must not re-arm undo for a deletion made before typing.
    func test_deletingABlankNote_doesNotReArmUndoForADeletionMadeBeforeAnEdit() {
        let model = seeded(["a", "b"], current: 0)
        model.deleteCurrent()                    // a is gone, showing b
        model.updateCurrentText("b, edited")     // typing: a's undo window is over
        XCTAssertTrue(model.newNote())
        XCTAssertTrue(model.deleteCurrent())     // the blank note: nothing to undo

        XCTAssertFalse(model.deleteUndoArmed)
        XCTAssertFalse(model.restoreDeleted())
        XCTAssertEqual(texts(model), ["b, edited"])
    }

    func test_reportingUnchangedText_doesNotDisarmUndo() {
        let model = seeded(["one", "two", "three"], current: 1)
        model.deleteCurrent()
        model.updateCurrentText("three")
        XCTAssertTrue(model.deleteUndoArmed)
        XCTAssertTrue(model.restoreDeleted())
        XCTAssertEqual(texts(model), ["one", "two", "three"])
    }

    func test_movingBetweenNotes_doesNotDisarmUndo() {
        let model = seeded(["one", "two", "three"], current: 1)
        model.deleteCurrent()
        XCTAssertTrue(model.goPrevious())
        XCTAssertTrue(model.deleteUndoArmed)
        XCTAssertTrue(model.restoreDeleted())
        XCTAssertEqual(texts(model), ["one", "two", "three"])
        XCTAssertEqual(model.current.text, "two")
    }

    func test_severalDeletes_restoreInReverseOrder() {
        let model = seeded(["one", "two", "three"], current: 0)
        let original = model.notes

        model.deleteCurrent() // one
        model.deleteCurrent() // two
        model.deleteCurrent() // three, the only note left
        XCTAssertEqual(model.notes.count, 1)
        XCTAssertTrue(model.current.isBlank)

        XCTAssertTrue(model.restoreDeleted())
        XCTAssertEqual(texts(model), ["three"])
        XCTAssertTrue(model.deleteUndoArmed)

        XCTAssertTrue(model.restoreDeleted())
        XCTAssertEqual(texts(model), ["two", "three"])
        XCTAssertEqual(model.current.text, "two")

        XCTAssertTrue(model.restoreDeleted())
        XCTAssertEqual(model.notes, original)
        XCTAssertEqual(model.current.text, "one")

        XCTAssertFalse(model.deleteUndoArmed)
        XCTAssertFalse(model.restoreDeleted())
    }

    func test_severalDeletesFromTheMiddle_restoreToTheirPlaces() {
        let model = seeded(["a", "b", "c", "d"], current: 1)
        let original = model.notes
        model.deleteCurrent() // b -> [a, c, d], showing c
        model.deleteCurrent() // c -> [a, d], showing d
        XCTAssertEqual(texts(model), ["a", "d"])

        XCTAssertTrue(model.restoreDeleted())
        XCTAssertEqual(texts(model), ["a", "c", "d"])
        XCTAssertEqual(model.current.text, "c")
        XCTAssertTrue(model.restoreDeleted())
        XCTAssertEqual(model.notes, original)
        XCTAssertEqual(model.current.text, "b")
    }

    /// FEATURES.md: "Blank notes are removed when you move away from them."
    /// Delete the last note, start a new one (Cmd+N or a swipe), then Cmd+Z:
    /// the restored note is shown, so the blank one has been left.
    func test_restore_whileShowingABlankNote_doesNotLeaveTheBlankNoteBehind() {
        let model = seeded(["one", "two"], current: 1)
        model.deleteCurrent()
        XCTAssertTrue(model.newNote())
        XCTAssertEqual(texts(model), ["one", ""])

        XCTAssertTrue(model.restoreDeleted())
        XCTAssertEqual(model.current.text, "two")
        XCTAssertEqual(texts(model), ["one", "two"])
    }

    func test_restore_whileShowingTheBlankNoteStartedBySwipingPastTheEnd_putsTheNoteBackInPlace() {
        let model = seeded(["one", "two", "three"], current: 1)
        let original = model.notes
        model.deleteCurrent()               // [one, three], showing three
        XCTAssertTrue(model.goNext())       // [one, three, blank]
        XCTAssertTrue(model.current.isBlank)

        XCTAssertTrue(model.restoreDeleted())
        XCTAssertEqual(model.notes, original)
        XCTAssertEqual(model.current.text, "two")
    }

    func test_restore_whileShowingANoteWithText_keepsThatNote() {
        let model = seeded(["one", "two", "three"], current: 2)
        model.deleteCurrent()               // [one, two], showing two
        XCTAssertTrue(model.goPrevious())   // showing one
        XCTAssertTrue(model.restoreDeleted())
        XCTAssertEqual(texts(model), ["one", "two", "three"])
        XCTAssertEqual(model.current.text, "three")
    }

    // MARK: - appending(_:to:)

    func test_appending_toAnEmptyNote_isTheItemAndALineBreak() {
        XCTAssertEqual(NotesModel.appending("copied", to: ""), "copied\n")
    }

    func test_appending_toTextWithoutATrailingBreak_startsANewLine() {
        XCTAssertEqual(NotesModel.appending("copied", to: "first"), "first\ncopied\n")
    }

    func test_appending_toTextEndingInABreak_addsNoEmptyLine() {
        XCTAssertEqual(NotesModel.appending("copied", to: "first\n"), "first\ncopied\n")
    }

    /// Markup and AppleNotesExport both accept `\r\n` text, so a note ending
    /// in `\r\n` already ends in a line break.
    func test_appending_toTextEndingInACRLFBreak_addsNoEmptyLine() {
        XCTAssertEqual(NotesModel.appending("copied", to: "first\r\n"), "first\r\ncopied\n")
    }

    func test_appending_twice_putsEachItemOnItsOwnLine() {
        let once = NotesModel.appending("a", to: "")
        XCTAssertEqual(NotesModel.appending("b", to: once), "a\nb\n")
    }

    func test_appending_dropsLineBreaksAroundTheItem() {
        XCTAssertEqual(NotesModel.appending("\n\ncopied\n\n", to: "first"), "first\ncopied\n")
        XCTAssertEqual(NotesModel.appending("copied\r\n", to: "first"), "first\ncopied\n")
    }

    func test_appending_keepsLineBreaksInsideTheItem() {
        XCTAssertEqual(NotesModel.appending("two\nlines", to: "first"), "first\ntwo\nlines\n")
    }

    func test_appending_keepsTheNoteAsItWas_beforeTheItem() {
        XCTAssertEqual(NotesModel.appending("x", to: "a\n\nb\n\n"), "a\n\nb\n\nx\n")
    }

    func test_appending_anEmptyItem_addsNothing() {
        XCTAssertEqual(NotesModel.appending("", to: "first"), "first")
        XCTAssertEqual(NotesModel.appending("\n\n", to: "first"), "first")
        XCTAssertEqual(NotesModel.appending("   ", to: "first"), "first")
        XCTAssertEqual(NotesModel.appending(" \t ", to: ""), "")
    }

    /// "An item with nothing in it adds nothing": spaces around a line break
    /// are still nothing.
    func test_appending_anItemOfOnlySpacesAndLineBreaks_addsNothing() {
        XCTAssertEqual(NotesModel.appending(" \n ", to: "first"), "first")
        XCTAssertEqual(NotesModel.appending("\t\n\n  ", to: ""), "")
    }

    /// "Surrounding blank lines in the item are dropped": a line holding only
    /// spaces is blank everywhere else in Core (`Note.isBlank`, Cmd+/).
    func test_appending_dropsSurroundingLinesThatHoldOnlySpaces() {
        XCTAssertEqual(NotesModel.appending("  \ncopied\n  ", to: "first"), "first\ncopied\n")
    }

    /// A bare `\r` is a line break to Markup, TextStats and the editing
    /// commands (and is what some apps put on the clipboard), so blank
    /// lines made of it are "blank lines around the item" as well.
    func test_appending_dropsLoneCarriageReturnsAroundTheItem() {
        XCTAssertEqual(NotesModel.appending("\rcopied\r", to: "first"), "first\ncopied\n")
    }

    func test_appending_keepsTheItemsOwnIndentation() {
        XCTAssertEqual(NotesModel.appending("    indented", to: "first"), "first\n    indented\n")
        XCTAssertEqual(NotesModel.appending("\n  a\n    b\n", to: ""), "  a\n    b\n")
    }

    func test_appending_keepsBlankLinesInsideTheItem() {
        XCTAssertEqual(NotesModel.appending("a\n\nb", to: "first"), "first\na\n\nb\n")
    }

    func test_appending_neverChangesWhatWasAlreadyInTheNote() {
        for text in ["", "a", "a\n", "a\n\n", "  ", "a\r\n", "- [x] done\n\ttabbed"] {
            for item in ["x", "", " \n ", "\nx\n", "two\nlines"] {
                XCTAssertTrue(
                    NotesModel.appending(item, to: text).hasPrefix(text),
                    "\(item.debugDescription) appended to \(text.debugDescription)"
                )
            }
        }
    }

    // MARK: - addition(for:to:)

    func test_addition_isTheItemAndALineBreak_whenTheNoteIsEmptyOrEndsInABreak() {
        XCTAssertEqual(NotesModel.addition(for: "copied", to: ""), "copied\n")
        XCTAssertEqual(NotesModel.addition(for: "copied", to: "first\n"), "copied\n")
        XCTAssertEqual(NotesModel.addition(for: "copied", to: "first\r\n"), "copied\n")
    }

    func test_addition_startsWithALineBreak_whenTheNoteDoesNotEndInOne() {
        XCTAssertEqual(NotesModel.addition(for: "copied", to: "first"), "\ncopied\n")
        XCTAssertEqual(NotesModel.addition(for: "copied", to: "first "), "\ncopied\n")
    }

    func test_addition_isNil_whenTheItemHoldsOnlyWhitespace() {
        XCTAssertNil(NotesModel.addition(for: "", to: "first"))
        XCTAssertNil(NotesModel.addition(for: "   ", to: "first"))
        XCTAssertNil(NotesModel.addition(for: "\n\n", to: "first"))
        XCTAssertNil(NotesModel.addition(for: " \n\t\r\n ", to: ""))
    }

    func test_addition_dropsBlankLinesAround_keepsLinesInsideAndIndentation() {
        XCTAssertEqual(NotesModel.addition(for: "\n  \n  a\n\n    b\n \n", to: ""), "  a\n\n    b\n")
    }

    /// Not stated in the doc comment; pinned as observed.
    func test_undocumented_addition_turnsCRLFInsideTheItemIntoPlainLineBreaks() {
        XCTAssertEqual(NotesModel.addition(for: "a\r\nb\r\n", to: ""), "a\nb\n")
    }

    func test_appending_isTheTextPlusTheAddition() {
        for (item, text) in [("x", "a"), ("x", "a\n"), ("  ", "a"), ("\nx\ny\n", "")] {
            XCTAssertEqual(
                NotesModel.appending(item, to: text),
                text + (NotesModel.addition(for: item, to: text) ?? "")
            )
        }
    }

    // MARK: - appendPasted

    func test_appendPasted_toANoteThatIsNotOnScreen_changesOnlyThatNote() {
        let model = seeded(["target", "on screen"], current: 1)
        let target = model.notes[0].id

        XCTAssertTrue(model.appendPasted("copied", toNoteWithID: target))
        XCTAssertEqual(texts(model), ["target\ncopied\n", "on screen"])
        XCTAssertEqual(model.currentIndex, 1)
        XCTAssertEqual(model.stats, TextStats.of("on screen"), "stats stay those of the note on screen")
    }

    func test_appendPasted_severalItems_stackOnTheirOwnLines() {
        let model = seeded(["target", "on screen"], current: 1)
        let target = model.notes[0].id
        model.appendPasted("a", toNoteWithID: target)
        model.appendPasted("b", toNoteWithID: target)
        XCTAssertEqual(model.notes[0].text, "target\na\nb\n")
    }

    func test_appendPasted_stampsModifiedOnTheTarget() {
        let old = Date(timeIntervalSince1970: 1_600_000_000)
        let target = Note(text: "target", created: old)
        let other = Note(text: "on screen", created: old)
        store.save(NotesFile(currentID: other.id, notes: [target, other]))
        let model = freshModel()

        let before = Date()
        model.appendPasted("copied", toNoteWithID: target.id)
        XCTAssertGreaterThanOrEqual(model.notes[0].modified, before)
        XCTAssertEqual(model.notes[1].modified, old)
    }

    func test_appendPasted_toTheNoteOnScreen_updatesStats() {
        let model = seeded(["one"])
        XCTAssertTrue(model.appendPasted("two three", toNoteWithID: model.current.id))
        XCTAssertEqual(model.current.text, "one\ntwo three\n")
        XCTAssertEqual(model.stats, TextStats.of("one\ntwo three\n"))
    }

    func test_appendPasted_toAMissingNote_returnsFalse_andChangesNothing() {
        let model = seeded(["one", "two"])
        XCTAssertFalse(model.appendPasted("copied", toNoteWithID: UUID()))
        XCTAssertEqual(texts(model), ["one", "two"])
    }

    func test_appendPasted_toADeletedNote_returnsFalse() {
        let model = seeded(["one", "two"], current: 0)
        let gone = model.current.id
        model.deleteCurrent()
        XCTAssertFalse(model.appendPasted("copied", toNoteWithID: gone))
        XCTAssertEqual(texts(model), ["two"])
    }

    func test_appendPasted_anEmptyItem_changesNothing_butTheNoteExists() {
        let model = seeded(["target", "on screen"], current: 1)
        XCTAssertTrue(model.appendPasted("\n", toNoteWithID: model.notes[0].id))
        XCTAssertEqual(texts(model), ["target", "on screen"])
    }

    func test_appendPasted_isWrittenByFlush() {
        let model = seeded(["target", "on screen"], current: 1)
        model.appendPasted("copied", toNoteWithID: model.notes[0].id)
        model.flush()
        XCTAssertEqual(texts(freshModel()), ["target\ncopied\n", "on screen"])
    }

    // MARK: - Importing

    func test_import_addsNotesAtTheEnd_andLeavesTheCurrentNoteWhereItIs() {
        let model = seeded(["one", "two"], current: 0)
        let imported = [Note(text: "x"), Note(text: "y")]
        model.importNotes(imported)
        XCTAssertEqual(texts(model), ["one", "two", "x", "y"])
        XCTAssertEqual(model.currentIndex, 0)
        XCTAssertEqual(model.current.text, "one")
        XCTAssertEqual(model.stats, TextStats.of("one"))
        XCTAssertEqual(Array(model.notes.suffix(2)), imported, "imported notes keep their ids and dates")
    }

    func test_import_skipsBlankNotes() {
        let model = seeded(["one"])
        model.importNotes([Note(text: "x"), Note(text: ""), Note(text: " \n "), Note(text: "y")])
        XCTAssertEqual(texts(model), ["one", "x", "y"])
    }

    func test_import_ofNothing_changesNothing() {
        let model = seeded(["one"])
        let before = model.notes
        model.importNotes([])
        model.importNotes([Note(text: ""), Note(text: "  ")])
        XCTAssertEqual(model.notes, before)
        XCTAssertEqual(model.currentIndex, 0)
    }

    func test_import_intoAFreshModel_replacesTheLoneBlankNote() {
        let model = freshModel()
        let imported = [Note(text: "x"), Note(text: "y")]
        model.importNotes(imported)
        XCTAssertEqual(model.notes, imported)
        XCTAssertFalse(model.current.isBlank)
        XCTAssertEqual(model.stats, TextStats.of(model.current.text))
    }

    /// Which imported note is shown after replacing the lone blank note is
    /// not documented; the code shows the last one, as on a first launch.
    func test_undocumented_import_intoAFreshModel_showsTheLastImportedNote() {
        let model = freshModel()
        model.importNotes([Note(text: "x"), Note(text: "y"), Note(text: "z")])
        XCTAssertEqual(model.currentIndex, 2)
        XCTAssertEqual(model.current.text, "z")
    }

    func test_import_ofOnlyBlankNotes_intoAFreshModel_keepsTheBlankNote() {
        let model = freshModel()
        let id = model.current.id
        model.importNotes([Note(text: "")])
        XCTAssertEqual(model.notes.count, 1)
        XCTAssertEqual(model.current.id, id)
    }

    func test_import_isWrittenToDisk() {
        let model = seeded(["one"])
        model.importNotes([Note(text: "x")])
        model.flush()
        XCTAssertEqual(texts(freshModel()), ["one", "x"])
    }

    // MARK: - Persistence

    func test_roundTrip_restoresNotesAndTheCurrentNote() {
        let first = freshModel()
        first.updateCurrentText("one")
        first.newNote()
        first.updateCurrentText("two")
        first.newNote()
        first.updateCurrentText("three 😀\nsecond line")
        first.goPrevious()
        first.flush()

        let second = freshModel()
        XCTAssertEqual(texts(second), ["one", "two", "three 😀\nsecond line"])
        XCTAssertEqual(second.notes.map(\.id), first.notes.map(\.id))
        XCTAssertEqual(second.currentIndex, 1)
        XCTAssertEqual(second.current.id, first.current.id)
        XCTAssertEqual(second.stats, TextStats.of("two"))
    }

    func test_roundTrip_keepsDatesToTheSecond() {
        let first = freshModel()
        first.updateCurrentText("one")
        first.flush()

        let second = freshModel()
        XCTAssertEqual(
            second.current.created.timeIntervalSinceReferenceDate,
            first.current.created.timeIntervalSinceReferenceDate, accuracy: 1
        )
        XCTAssertEqual(
            second.current.modified.timeIntervalSinceReferenceDate,
            first.current.modified.timeIntervalSinceReferenceDate, accuracy: 1
        )
    }

    func test_typedText_isNotOnDisk_untilFlush() {
        let model = freshModel()
        model.updateCurrentText("typed")
        XCTAssertTrue(freshModel().current.isBlank, "the debounced save has not fired yet")

        model.flush()
        XCTAssertEqual(freshModel().current.text, "typed")
    }

    func test_flush_writesTheNotesFileInTheStoreDirectory() {
        let model = freshModel()
        model.updateCurrentText("typed")
        model.flush()
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.fileURL.path))
        XCTAssertEqual(
            store.fileURL.deletingLastPathComponent().standardizedFileURL.path,
            directory.standardizedFileURL.path
        )
    }

    func test_deletion_survivesARelaunch() {
        let first = seeded(["one", "two", "three"], current: 1)
        first.deleteCurrent()
        first.flush()

        let second = freshModel()
        XCTAssertEqual(texts(second), ["one", "three"])
        XCTAssertEqual(second.current.text, "three")
    }

    func test_restoredNote_survivesARelaunch() {
        let first = seeded(["one", "two", "three"], current: 1)
        first.deleteCurrent()
        first.restoreDeleted()
        first.flush()

        let second = freshModel()
        XCTAssertEqual(texts(second), ["one", "two", "three"])
        XCTAssertEqual(second.current.text, "two")
    }

    func test_undoOfADelete_doesNotSurviveARelaunch() {
        let first = seeded(["one", "two"], current: 1)
        first.deleteCurrent()
        first.flush()

        let second = freshModel()
        XCTAssertFalse(second.deleteUndoArmed)
        XCTAssertFalse(second.restoreDeleted())
        XCTAssertEqual(texts(second), ["one"])
    }

    func test_fileWithoutACurrentNote_opensOnTheLastNote() {
        let notes = [Note(text: "one"), Note(text: "two"), Note(text: "three")]
        store.save(NotesFile(currentID: nil, notes: notes))
        let model = freshModel()
        XCTAssertEqual(model.currentIndex, 2)
        XCTAssertEqual(model.current.text, "three")
    }

    func test_fileWhoseCurrentNoteIsGone_opensOnTheLastNote() {
        let notes = [Note(text: "one"), Note(text: "two")]
        store.save(NotesFile(currentID: UUID(), notes: notes))
        let model = freshModel()
        XCTAssertEqual(model.currentIndex, 1)
    }
}
