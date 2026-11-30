import Foundation
import Combine

/// The notes, which one is on screen, and every rule about moving between
/// them. Free of AppKit so all of it is covered by tests.
final class NotesModel: ObservableObject {
    @Published private(set) var notes: [Note]
    @Published private(set) var currentIndex: Int
    @Published private(set) var stats: TextStats

    /// True straight after a note was deleted and until the next text edit:
    /// while it holds, Undo brings the note back instead of undoing typing.
    private(set) var deleteUndoArmed = false

    private let store: NoteStore
    private let saveDelay: TimeInterval
    private var pendingSave: DispatchWorkItem?
    private var deleted: [(note: Note, index: Int)] = []
    private static let deletedKept = 20

    init(store: NoteStore = NoteStore(), saveDelay: TimeInterval = 0.5) {
        self.store = store
        self.saveDelay = saveDelay
        let file = store.load()
        let loaded = file.notes.isEmpty ? [Note()] : file.notes
        let index = file.currentID.flatMap { id in loaded.firstIndex { $0.id == id } } ?? loaded.count - 1
        notes = loaded
        currentIndex = index
        stats = TextStats.of(loaded[index].text)
    }

    var current: Note { notes[currentIndex] }

    func index(of id: UUID) -> Int? {
        notes.firstIndex { $0.id == id }
    }

    // MARK: - Text

    /// The editor reporting what is now in the note on screen.
    func updateCurrentText(_ text: String) {
        guard notes[currentIndex].text != text else { return }
        notes[currentIndex].text = text
        notes[currentIndex].modified = Date()
        stats = TextStats.of(text)
        // Typing closes the undo window for good: a later delete must not
        // bring back notes deleted before this edit.
        deleteUndoArmed = false
        deleted.removeAll()
        scheduleSave()
    }

    /// What AutoPaste adds to `text` for one copied item, or nil when the
    /// item holds nothing but whitespace: a line break first if the note
    /// does not already end in one, then the item, then a line break so the
    /// next item starts on a fresh line. Blank lines around the item are
    /// dropped; lines inside it, and its indentation, are kept.
    static func addition(for item: String, to text: String) -> String? {
        var lines = item
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
        func isBlank(_ line: String) -> Bool {
            line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        while let first = lines.first, isBlank(first) { lines.removeFirst() }
        while let last = lines.last, isBlank(last) { lines.removeLast() }
        guard !lines.isEmpty else { return nil }
        // `Character.isNewline`, not `hasSuffix("\n")`: a note ending in
        // "\r\n" ends in one character that is not equal to "\n".
        let needsBreak = text.last.map { !$0.isNewline } ?? false
        return (needsBreak ? "\n" : "") + lines.joined(separator: "\n") + "\n"
    }

    static func appending(_ item: String, to text: String) -> String {
        text + (addition(for: item, to: text) ?? "")
    }

    /// Appends a copied item to a note that is not on screen. Returns false
    /// when the note no longer exists.
    @discardableResult
    func appendPasted(_ item: String, toNoteWithID id: UUID) -> Bool {
        guard let index = index(of: id) else { return false }
        let updated = Self.appending(item, to: notes[index].text)
        guard updated != notes[index].text else { return true }
        notes[index].text = updated
        notes[index].modified = Date()
        if index == currentIndex { stats = TextStats.of(updated) }
        scheduleSave()
        return true
    }

    // MARK: - Navigation

    /// Forward one note. Past the last note this starts a new one, unless the
    /// last note is still blank. Returns whether anything changed.
    @discardableResult
    func goNext() -> Bool {
        if currentIndex < notes.count - 1 {
            move(to: currentIndex + 1)
            return true
        }
        guard !current.isBlank else { return false }
        notes.append(Note())
        move(to: notes.count - 1)
        return true
    }

    @discardableResult
    func goPrevious() -> Bool {
        guard currentIndex > 0 else { return false }
        move(to: currentIndex - 1)
        return true
    }

    /// A new note at the end. Refused while the note on screen is blank:
    /// that one is the new note.
    @discardableResult
    func newNote() -> Bool {
        guard !current.isBlank else { return false }
        notes.append(Note())
        move(to: notes.count - 1)
        return true
    }

    /// Leaves the current note for the one at `target`. A blank note that is
    /// left behind is removed.
    private func move(to target: Int) {
        let leaving = currentIndex
        var target = target
        if leaving != target, notes.count > 1, notes[leaving].isBlank {
            notes.remove(at: leaving)
            if target > leaving { target -= 1 }
        }
        currentIndex = min(max(target, 0), notes.count - 1)
        stats = TextStats.of(current.text)
        flush()
    }

    // MARK: - Deleting

    /// Deletes the note on screen. The next note takes its place, or the
    /// previous one when it was last. The only note is emptied rather than
    /// removed, so there is always a note. Returns whether anything changed.
    @discardableResult
    func deleteCurrent() -> Bool {
        let note = current
        if notes.count == 1 {
            guard !note.isBlank else { return false }
            remember(note, at: 0)
            notes = [Note()]
            currentIndex = 0
        } else {
            if !note.isBlank { remember(note, at: currentIndex) }
            notes.remove(at: currentIndex)
            currentIndex = min(currentIndex, notes.count - 1)
        }
        deleteUndoArmed = !deleted.isEmpty
        stats = TextStats.of(current.text)
        flush()
        return true
    }

    private func remember(_ note: Note, at index: Int) {
        deleted.append((note, index))
        if deleted.count > Self.deletedKept { deleted.removeFirst() }
    }

    /// Puts the most recently deleted note back where it was and shows it.
    /// Only while `deleteUndoArmed`. Returns whether a note came back.
    @discardableResult
    func restoreDeleted() -> Bool {
        guard deleteUndoArmed, let last = deleted.popLast() else { return false }
        // Restoring shows the restored note, which means leaving the one on
        // screen; like any blank note that is left, it is removed.
        if current.isBlank {
            notes.remove(at: currentIndex)
        }
        let index = min(last.index, notes.count)
        notes.insert(last.note, at: index)
        currentIndex = index
        deleteUndoArmed = !deleted.isEmpty
        stats = TextStats.of(current.text)
        flush()
        return true
    }

    // MARK: - Importing

    /// Adds notes at the end, leaving the current note where it is. A lone
    /// blank note is replaced rather than kept in front of the imports.
    func importNotes(_ imported: [Note]) {
        let incoming = imported.filter { !$0.isBlank }
        guard !incoming.isEmpty else { return }
        if notes.count == 1, notes[0].isBlank {
            notes = incoming
            currentIndex = notes.count - 1
        } else {
            notes.append(contentsOf: incoming)
        }
        stats = TextStats.of(current.text)
        flush()
    }

    // MARK: - Persistence

    private var snapshot: NotesFile {
        NotesFile(currentID: current.id, notes: notes)
    }

    private func scheduleSave() {
        pendingSave?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pendingSave = nil
            self.store.save(self.snapshot)
        }
        pendingSave = work
        DispatchQueue.main.asyncAfter(deadline: .now() + saveDelay, execute: work)
    }

    /// Writes now, cancelling any save that was waiting.
    func flush() {
        pendingSave?.cancel()
        pendingSave = nil
        store.save(snapshot)
    }
}
