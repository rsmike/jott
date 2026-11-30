import Foundation

/// What the bar says on its left.
enum BarLabel {
    /// In order of precedence: a short confirmation while one is showing;
    /// the counts of the selection while there is one; "New note created"
    /// for a note with nothing in it yet; otherwise the note's own counts. All
    /// but the confirmation start with the note's position.
    static func text(
        index: Int,
        count: Int,
        stats: TextStats,
        isBlank: Bool,
        selection: TextStats?,
        message: String?,
        locale: Locale = .current
    ) -> String {
        if let message { return message }
        let position = "\(index + 1) / \(count)"
        if let selection { return "\(position) · \(selection.summary(locale: locale)) selected" }
        if isBlank { return "\(position) · New note created" }
        return "\(position) · \(stats.summary(locale: locale))"
    }
}
