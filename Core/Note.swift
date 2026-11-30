import Foundation

/// One note: plain text with a stable identity.
struct Note: Identifiable, Equatable, Codable {
    let id: UUID
    var text: String
    var created: Date
    var modified: Date

    init(id: UUID = UUID(), text: String = "", created: Date = Date(), modified: Date? = nil) {
        self.id = id
        self.text = text
        self.created = created
        self.modified = modified ?? created
    }

    var isBlank: Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// What is written to `notes.json`.
struct NotesFile: Codable, Equatable {
    var version: Int = 1
    /// The note that was on screen when the file was saved.
    var currentID: UUID?
    var notes: [Note]
}
