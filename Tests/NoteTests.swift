import XCTest

final class NoteTests: XCTestCase {
    func test_newNote_isEmpty_andModifiedWhenCreated() {
        let note = Note()
        XCTAssertEqual(note.text, "")
        XCTAssertEqual(note.modified, note.created)
        XCTAssertTrue(note.isBlank)
    }

    func test_newNotes_haveDistinctIDs() {
        XCTAssertNotEqual(Note().id, Note().id)
    }

    func test_explicitModifiedDate_isKept() {
        let created = Date(timeIntervalSince1970: 1_700_000_000)
        let modified = created.addingTimeInterval(3600)
        let note = Note(text: "x", created: created, modified: modified)
        XCTAssertEqual(note.created, created)
        XCTAssertEqual(note.modified, modified)
    }

    func test_isBlank_forEmptyAndWhitespaceOnlyText() {
        XCTAssertTrue(Note(text: "").isBlank)
        XCTAssertTrue(Note(text: " ").isBlank)
        XCTAssertTrue(Note(text: "\n\n").isBlank)
        XCTAssertTrue(Note(text: " \t\r\n ").isBlank)
    }

    func test_isBlank_isFalseOnceThereIsAnyVisibleCharacter() {
        XCTAssertFalse(Note(text: "a").isBlank)
        XCTAssertFalse(Note(text: "  \n x \n").isBlank)
        XCTAssertFalse(Note(text: "-").isBlank)
        XCTAssertFalse(Note(text: "😀").isBlank)
    }

    func test_note_survivesAJSONRoundTrip() throws {
        let note = Note(
            text: "line one\n- [x] two 😀",
            created: Date(timeIntervalSince1970: 1_700_000_000),
            modified: Date(timeIntervalSince1970: 1_700_000_500)
        )
        let data = try JSONEncoder().encode(note)
        XCTAssertEqual(try JSONDecoder().decode(Note.self, from: data), note)
    }

    func test_notesFile_isVersion1_andSurvivesAJSONRoundTrip() throws {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let notes = [Note(text: "a", created: date), Note(text: "b", created: date)]
        let file = NotesFile(currentID: notes[1].id, notes: notes)
        XCTAssertEqual(file.version, 1)
        let data = try JSONEncoder().encode(file)
        XCTAssertEqual(try JSONDecoder().decode(NotesFile.self, from: data), file)
    }
}
