import XCTest

final class NoteStoreTests: XCTestCase {
    private var directory: URL!
    private var store: NoteStore!
    private let fileManager = FileManager.default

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

    private func writeRaw(_ contents: String) throws {
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(contents.utf8).write(to: store.fileURL)
    }

    private func unreadableFiles() -> [String] {
        Scratch.fileNames(in: directory).filter { $0.hasPrefix("notes.unreadable-") && $0.hasSuffix(".json") }
    }

    /// The contents of the one quarantined file; fails unless there is exactly one.
    private func onlyUnreadableContents(file: StaticString = #filePath, line: UInt = #line) throws -> String {
        let moved = unreadableFiles()
        XCTAssertEqual(
            moved.count, 1,
            "expected one notes.unreadable-*.json, found \(Scratch.fileNames(in: directory))",
            file: file, line: line
        )
        let name = try XCTUnwrap(moved.first, file: file, line: line)
        return try String(contentsOf: directory.appendingPathComponent(name), encoding: .utf8)
    }

    private func backupNames() -> [String] {
        Scratch.fileNames(in: store.backupsURL).filter { $0.hasPrefix("notes-") && $0.hasSuffix(".json") }
    }

    /// A local-time date, since backup names are stamped in local time.
    private func localDate(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int, _ second: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let components = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: second)
        return calendar.date(from: components)!
    }

    private let wholeSecond = Date(timeIntervalSince1970: 1_700_000_000)

    private func sampleFile() -> NotesFile {
        let notes = [
            Note(text: "first", created: wholeSecond),
            Note(text: "second 😀\nline two", created: wholeSecond, modified: wholeSecond.addingTimeInterval(60)),
        ]
        return NotesFile(currentID: notes[0].id, notes: notes)
    }

    // MARK: - Locations

    func test_paths_areInsideTheGivenDirectory() {
        XCTAssertEqual(store.fileURL.lastPathComponent, "notes.json")
        XCTAssertEqual(store.fileURL.deletingLastPathComponent().standardizedFileURL.path, directory.standardizedFileURL.path)
        XCTAssertEqual(store.backupsURL.deletingLastPathComponent().standardizedFileURL.path, directory.standardizedFileURL.path)
        XCTAssertEqual(store.themesURL.deletingLastPathComponent().standardizedFileURL.path, directory.standardizedFileURL.path)
    }

    func test_folderNames_matchTheSpec() {
        XCTAssertEqual(store.backupsURL.lastPathComponent, "Backups")
        XCTAssertEqual(store.themesURL.lastPathComponent, "Themes")
    }

    func test_fileWithNoNotesInIt_stillGivesOneBlankNote() throws {
        try writeRaw("{\"version\":1,\"notes\":[]}")
        let file = store.load()
        XCTAssertEqual(file.notes.count, 1)
        XCTAssertTrue(file.notes[0].isBlank)
    }

    func test_tenBackupsAreKept() {
        XCTAssertEqual(NoteStore.backupsKept, 10)
    }

    func test_dataDirOverride_replacesTheDefaultDirectory() {
        let previous = ProcessInfo.processInfo.environment["JOTT_DATA_DIR"]
        defer {
            if let previous { setenv("JOTT_DATA_DIR", previous, 1) } else { unsetenv("JOTT_DATA_DIR") }
        }

        let override = Scratch.newDirectoryURL()
        setenv("JOTT_DATA_DIR", override.path, 1)
        XCTAssertTrue(NoteStore.isUsingOverrideDirectory)
        XCTAssertEqual(NoteStore.defaultDirectory().standardizedFileURL.path, override.standardizedFileURL.path)

        setenv("JOTT_DATA_DIR", "", 1)
        XCTAssertFalse(NoteStore.isUsingOverrideDirectory)
        XCTAssertTrue(NoteStore.defaultDirectory().path.hasSuffix("/Application Support/Jott"))

        unsetenv("JOTT_DATA_DIR")
        XCTAssertFalse(NoteStore.isUsingOverrideDirectory)
        XCTAssertTrue(NoteStore.defaultDirectory().path.hasSuffix("/Application Support/Jott"))
    }

    // MARK: - Loading

    func test_missingFile_givesOneBlankNote() {
        let file = store.load()
        XCTAssertEqual(file.notes.count, 1)
        XCTAssertTrue(file.notes[0].isBlank)
        XCTAssertNil(file.currentID)
    }

    func test_loadingAMissingFile_writesNothing() {
        _ = store.load()
        XCTAssertFalse(fileManager.fileExists(atPath: store.fileURL.path))
        XCTAssertEqual(unreadableFiles(), [])
    }

    func test_saveThenLoad_roundTrips() {
        let file = sampleFile()
        XCTAssertTrue(store.save(file))
        XCTAssertEqual(store.load(), file)
    }

    func test_save_createsTheDirectory() {
        XCTAssertFalse(fileManager.fileExists(atPath: directory.path))
        XCTAssertTrue(store.save(sampleFile()))
        XCTAssertTrue(fileManager.fileExists(atPath: store.fileURL.path))
    }

    func test_save_replacesThePreviousFile() {
        store.save(sampleFile())
        let replacement = NotesFile(currentID: nil, notes: [Note(text: "only", created: wholeSecond)])
        store.save(replacement)
        XCTAssertEqual(store.load(), replacement)
    }

    func test_emptyFile_givesOneBlankNote_withoutQuarantine() throws {
        try writeRaw("")
        let file = store.load()
        XCTAssertEqual(file.notes.count, 1)
        XCTAssertTrue(file.notes[0].isBlank)
        XCTAssertEqual(unreadableFiles(), [])
    }

    // MARK: - Unreadable files

    func test_corruptFile_givesOneBlankNote() throws {
        try writeRaw("{ this is not json")
        let file = store.load()
        XCTAssertEqual(file.notes.count, 1)
        XCTAssertTrue(file.notes[0].isBlank)
    }

    func test_corruptFile_isMovedAside_withItsContentsIntact() throws {
        let garbage = "{ this is not json"
        try writeRaw(garbage)
        _ = store.load()

        XCTAssertFalse(fileManager.fileExists(atPath: store.fileURL.path), "the unreadable file must leave notes.json")
        XCTAssertEqual(try onlyUnreadableContents(), garbage)
    }

    func test_corruptFile_isNotOverwrittenByTheNextSave() throws {
        let garbage = "years of notes, slightly damaged"
        try writeRaw(garbage)
        let loaded = store.load()
        XCTAssertTrue(store.save(loaded))

        XCTAssertEqual(try onlyUnreadableContents(), garbage)
        XCTAssertEqual(store.load().notes.count, 1, "the new notes.json is readable")
        XCTAssertEqual(unreadableFiles().count, 1, "and reading it quarantines nothing more")
    }

    func test_modelStartedOnACorruptFile_keepsTheOriginalThroughItsSaves() throws {
        let garbage = "{\"version\":1,\"notes\":[{\"id\":\"truncated"
        try writeRaw(garbage)

        let model = NotesModel(store: store, saveDelay: 3600)
        XCTAssertEqual(model.notes.count, 1)
        XCTAssertTrue(model.current.isBlank)
        model.updateCurrentText("new text")
        model.flush()

        XCTAssertEqual(try onlyUnreadableContents(), garbage)
        XCTAssertEqual(store.load().notes.map(\.text), ["new text"])
    }

    func test_jsonOfTheWrongShape_isMovedAside() throws {
        try writeRaw("{\"something\": \"else\"}")
        let file = store.load()
        XCTAssertEqual(file.notes.count, 1)
        XCTAssertTrue(file.notes[0].isBlank)
        XCTAssertEqual(unreadableFiles().count, 1)
    }

    func test_twoCorruptFilesInARow_areBothKept() throws {
        try writeRaw("first damage")
        _ = store.load()
        try writeRaw("second damage")
        _ = store.load()

        let moved = unreadableFiles()
        XCTAssertEqual(moved.count, 2)
        let contents = try moved.map { try String(contentsOf: directory.appendingPathComponent($0), encoding: .utf8) }
        XCTAssertEqual(Set(contents), ["first damage", "second damage"])
    }

    // MARK: - Backups

    func test_backUp_writesADatedCopyOfTheNotesFile() throws {
        store.save(sampleFile())
        store.backUp(now: localDate(2026, 11, 30, 12, 34, 56))

        XCTAssertEqual(backupNames(), ["notes-20261130-123456.json"])
        let copy = try Data(contentsOf: store.backupsURL.appendingPathComponent("notes-20261130-123456.json"))
        XCTAssertEqual(copy, try Data(contentsOf: store.fileURL))
    }

    func test_backUp_leavesTheNotesFileAsItWas() throws {
        store.save(sampleFile())
        let before = try Data(contentsOf: store.fileURL)
        store.backUp(now: localDate(2026, 11, 30, 12, 0, 0))
        XCTAssertEqual(try Data(contentsOf: store.fileURL), before)
    }

    func test_backUp_stampsSingleDigitFieldsWithLeadingZeros() {
        store.save(sampleFile())
        store.backUp(now: localDate(2027, 1, 2, 3, 4, 5))
        XCTAssertEqual(backupNames(), ["notes-20270102-030405.json"])
    }

    func test_backUp_withNoNotesFile_writesNothing() {
        store.backUp(now: localDate(2026, 11, 30, 12, 0, 0))
        XCTAssertEqual(Scratch.fileNames(in: store.backupsURL), [])
    }

    func test_backUp_skipsAFileWithOnlyBlankNotes() {
        store.save(NotesFile(currentID: nil, notes: [Note(), Note(text: "  \n\t")]))
        store.backUp(now: localDate(2026, 11, 30, 12, 0, 0))
        XCTAssertEqual(Scratch.fileNames(in: store.backupsURL), [])
    }

    func test_backUp_copiesAFileWithOneRealNoteAmongBlankOnes() {
        store.save(NotesFile(currentID: nil, notes: [Note(), Note(text: "real"), Note()]))
        store.backUp(now: localDate(2026, 11, 30, 12, 0, 0))
        XCTAssertEqual(backupNames().count, 1)
    }

    func test_backUp_skipsAnUnreadableFile() throws {
        try writeRaw("not json")
        store.backUp(now: localDate(2026, 11, 30, 12, 0, 0))
        XCTAssertEqual(Scratch.fileNames(in: store.backupsURL), [])
    }

    func test_backUp_onDifferentDays_keepsEachCopy() {
        store.save(sampleFile())
        store.backUp(now: localDate(2026, 11, 29, 9, 0, 0))
        store.backUp(now: localDate(2026, 11, 30, 9, 0, 0))
        XCTAssertEqual(backupNames(), ["notes-20261129-090000.json", "notes-20261130-090000.json"])
    }

    func test_backUp_prunesToTheNewestTen() {
        store.save(sampleFile())
        for day in 1...13 {
            store.backUp(now: localDate(2026, 10, day, 8, 0, 0))
        }
        let expected = (4...13).map { String(format: "notes-202610%02d-080000.json", $0) }
        XCTAssertEqual(backupNames(), expected)
        XCTAssertEqual(backupNames().count, NoteStore.backupsKept)
    }

    func test_backUp_prunesByDate_notByTheOrderBackupsWereMade() {
        store.save(sampleFile())
        // Newest first: the copies made last are the oldest by name.
        for day in (1...12).reversed() {
            store.backUp(now: localDate(2026, 10, day, 8, 0, 0))
        }
        let expected = (3...12).map { String(format: "notes-202610%02d-080000.json", $0) }
        XCTAssertEqual(backupNames(), expected)
    }

    func test_backUp_leavesOtherFilesInTheBackupsFolderAlone() throws {
        store.save(sampleFile())
        try fileManager.createDirectory(at: store.backupsURL, withIntermediateDirectories: true)
        let stray = store.backupsURL.appendingPathComponent("README.txt")
        try Data("keep me".utf8).write(to: stray)

        for day in 1...12 {
            store.backUp(now: localDate(2026, 10, day, 8, 0, 0))
        }
        XCTAssertTrue(fileManager.fileExists(atPath: stray.path))
        XCTAssertEqual(backupNames().count, 10)
    }

    func test_backUp_copiesTheFileAsItStands_notTheLatestInMemoryState() throws {
        store.save(sampleFile())
        let onDisk = try Data(contentsOf: store.fileURL)
        store.backUp(now: localDate(2026, 11, 30, 12, 0, 0))
        store.save(NotesFile(currentID: nil, notes: [Note(text: "changed after the backup")]))

        let copy = try Data(contentsOf: store.backupsURL.appendingPathComponent("notes-20261130-120000.json"))
        XCTAssertEqual(copy, onDisk)
    }
}
