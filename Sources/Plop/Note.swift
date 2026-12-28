import Foundation

struct Note: Identifiable, Equatable {
    /// The file name. It ends in the note's color, so it only changes when the color does.
    let id: String
    var text: String
    var modified: Date

    /// The first line that has something on it, without Markdown heading marks.
    var title: String {
        // Looks at one line at a time, because this runs on every keystroke and notes can be long.
        var rest = text[...]
        while !rest.isEmpty {
            let lineEnd = rest.firstIndex(where: \.isNewline) ?? rest.endIndex
            let title = rest[..<lineEnd].drop { $0 == "#" || $0.isWhitespace }.trimmingCharacters(in: .whitespaces)
            if !title.isEmpty { return String(title.prefix(120)) }
            rest = rest[lineEnd...].dropFirst()
        }
        return "New note"
    }

    var color: NoteColor { NoteColor(noteID: id) }

    var lineCount: Int { text.lineStarts.count }

    var isBlank: Bool { text.allSatisfy(\.isWhitespace) }
}
