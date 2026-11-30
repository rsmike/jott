import Foundation

/// Runs the AppleScript that creates a note in Apple Notes.
///
/// `osascript` is run off the main thread because Notes may need launching,
/// which can take seconds. macOS asks for permission to control Notes the
/// first time.
enum AppleNotesSender {
    enum Outcome: Equatable {
        case sent
        /// The user has not allowed Jott to control Notes.
        case notPermitted
        case failed(String)
    }

    static func send(text: String, date: Date = Date(), completion: @escaping (Outcome) -> Void) {
        let arguments = AppleNotesExport.arguments(title: AppleNotesExport.title(for: date), text: text)
        DispatchQueue.global(qos: .userInitiated).async {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = arguments
            let errorPipe = Pipe()
            process.standardError = errorPipe
            process.standardOutput = FileHandle.nullDevice

            let outcome: Outcome
            do {
                try process.run()
                let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                if process.terminationStatus == 0 {
                    outcome = .sent
                } else {
                    let message = (String(data: errorData, encoding: .utf8) ?? "")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    // -1743: not authorised to send Apple events to Notes.
                    outcome = message.contains("-1743") ? .notPermitted : .failed(message)
                }
            } catch {
                outcome = .failed(error.localizedDescription)
            }
            DispatchQueue.main.async { completion(outcome) }
        }
    }
}
