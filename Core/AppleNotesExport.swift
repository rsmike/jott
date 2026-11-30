import Foundation

/// Builds what Cmd+S sends to Apple Notes: a new note in the default folder,
/// titled so it is easy to spot and clean up later.
enum AppleNotesExport {
    /// "Jott Note from 30.11.2026"
    static func title(for date: Date, calendar: Calendar = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "dd.MM.yyyy"
        return "Jott Note from \(formatter.string(from: date))"
    }

    /// The new note's body, as the HTML that Notes expects. Notes makes
    /// the first line the note's title, so the title comes first; then an
    /// empty line; then the text, one line at a time, escaped, with its
    /// Markdown markers left as they are.
    static func html(title: String, text: String) -> String {
        var html = "<div><h1>\(escape(title))</h1></div><div><br></div>"
        let lines = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
        for line in lines {
            html += line.isEmpty ? "<div><br></div>" : "<div>\(escapeLine(line))</div>"
        }
        return html
    }

    static func escape(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    /// Escapes one line, keeping its indentation: HTML would otherwise
    /// collapse leading spaces and nested list items would lose their level.
    static func escapeLine(_ line: String) -> String {
        var indent = ""
        var rest = Substring(line)
        while let first = rest.first, first == " " || first == "\t" {
            indent += first == "\t" ? "&nbsp;&nbsp;&nbsp;&nbsp;" : "&nbsp;"
            rest = rest.dropFirst()
        }
        return indent + escape(String(rest))
    }

    /// The AppleScript that creates the note. The body (title included)
    /// arrives as an argument, so no note text is ever spliced into script
    /// source.
    static let script = """
    on run argv
        set theBody to item 1 of argv
        tell application "Notes"
            make new note with properties {body:theBody}
        end tell
    end run
    """

    /// Arguments for `/usr/bin/osascript`.
    static func arguments(title: String, text: String) -> [String] {
        ["-e", script, html(title: title, text: text)]
    }
}
