import Foundation

/// Reads and writes the notes file, and keeps dated backups beside it.
struct NoteStore {
    static let backupsKept = 10

    let directory: URL

    init(directory: URL = NoteStore.defaultDirectory()) {
        self.directory = directory
    }

    /// `~/Library/Application Support/Jott`, or the folder named by the
    /// `JOTT_DATA_DIR` environment variable, so a test or trial run can never
    /// touch the real notes.
    static func defaultDirectory() -> URL {
        if let override = ProcessInfo.processInfo.environment["JOTT_DATA_DIR"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Jott", isDirectory: true)
    }

    static var isUsingOverrideDirectory: Bool {
        !(ProcessInfo.processInfo.environment["JOTT_DATA_DIR"] ?? "").isEmpty
    }

    var fileURL: URL { directory.appendingPathComponent("notes.json", isDirectory: false) }
    var backupsURL: URL { directory.appendingPathComponent("Backups", isDirectory: true) }
    var themesURL: URL { directory.appendingPathComponent("Themes", isDirectory: true) }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    private static let stampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter
    }()

    /// The saved notes, or one empty note when there are none. If the file
    /// is there but cannot be read as notes, it is renamed and kept, so the
    /// next save does not replace it.
    func load() -> NotesFile {
        guard let data = try? Data(contentsOf: fileURL) else {
            return NotesFile(notes: [Note()])
        }
        if let file = try? Self.decoder.decode(NotesFile.self, from: data) {
            return file.notes.isEmpty ? NotesFile(notes: [Note()]) : file
        }
        if !data.isEmpty {
            setUnreadableFileAside()
        }
        return NotesFile(notes: [Note()])
    }

    @discardableResult
    func save(_ file: NotesFile) -> Bool {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try Self.encoder.encode(file)
            try data.write(to: fileURL, options: .atomic)
            return true
        } catch {
            NSLog("Jott: could not save notes to \(fileURL.path): \(error.localizedDescription)")
            return false
        }
    }

    /// Copies the notes file as it stands into `Backups/` under a dated name
    /// and prunes the oldest copies. Called once per launch, before anything
    /// is written. A file with nothing in it is never backed up.
    func backUp(now: Date = Date()) {
        guard let data = try? Data(contentsOf: fileURL),
              let file = try? Self.decoder.decode(NotesFile.self, from: data),
              file.notes.contains(where: { !$0.isBlank })
        else { return }

        let fileManager = FileManager.default
        try? fileManager.createDirectory(at: backupsURL, withIntermediateDirectories: true)
        let name = "notes-\(Self.stampFormatter.string(from: now)).json"
        let destination = backupsURL.appendingPathComponent(name)
        if !fileManager.fileExists(atPath: destination.path) {
            try? data.write(to: destination, options: .atomic)
        }

        let existing = (try? fileManager.contentsOfDirectory(at: backupsURL, includingPropertiesForKeys: nil)) ?? []
        let dated = existing
            .filter { $0.lastPathComponent.hasPrefix("notes-") && $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
        for stale in dated.dropFirst(Self.backupsKept) {
            try? fileManager.removeItem(at: stale)
        }
    }

    private func setUnreadableFileAside() {
        let fileManager = FileManager.default
        let stamp = Self.stampFormatter.string(from: Date())
        var kept = directory.appendingPathComponent("notes.unreadable-\(stamp).json")
        var attempt = 2
        while fileManager.fileExists(atPath: kept.path) {
            kept = directory.appendingPathComponent("notes.unreadable-\(stamp)-\(attempt).json")
            attempt += 1
        }
        do {
            try fileManager.moveItem(at: fileURL, to: kept)
            NSLog("Jott: notes.json could not be read as notes; it was kept as \(kept.lastPathComponent)")
        } catch {
            NSLog("Jott: notes.json could not be read as notes, and renaming it failed: \(error.localizedDescription)")
        }
    }
}
