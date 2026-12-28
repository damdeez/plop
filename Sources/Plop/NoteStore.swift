import Foundation

struct Note: Identifiable, Equatable {
    /// The file name, which never changes once the note exists.
    let id: String
    var text: String
    var modified: Date

    /// The first line that has something on it, without Markdown heading marks.
    var title: String {
        for line in text.split(whereSeparator: \.isNewline) {
            let title = line.drop { $0 == "#" || $0.isWhitespace }.trimmingCharacters(in: .whitespaces)
            if !title.isEmpty { return String(title.prefix(120)) }
        }
        return "New note"
    }

    var ink: Ink { Ink(noteID: id) }

    var lineCount: Int { GutterView.lineStarts(in: text).count }

    var isBlank: Bool { text.allSatisfy(\.isWhitespace) }
}

/// Keeps each note as a plain UTF-8 text file in one folder.
@MainActor
final class NoteStore {
    let directory: URL
    /// Most recently edited first.
    private(set) var notes: [Note] = []

    init(directory: URL) throws {
        self.directory = directory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try reload()
    }

    static var defaultDirectory: URL {
        if let override = ProcessInfo.processInfo.environment["PLOP_NOTES_DIR"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        return URL.applicationSupportDirectory.appending(path: "Plop/Notes", directoryHint: .isDirectory)
    }

    /// Reads the folder again. Files that aren't UTF-8 text are left alone and not listed.
    func reload() throws {
        let files = try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.contentModificationDateKey], options: .skipsHiddenFiles)
        notes = files.compactMap { file in
            guard file.pathExtension == "txt",
                let data = try? Data(contentsOf: file),
                let text = String(data: data, encoding: .utf8)
            else { return nil }
            // Read through a fresh URL: resource values are cached on the instance.
            let modified = (try? URL(fileURLWithPath: file.path).resourceValues(forKeys: [.contentModificationDateKey]))?
                .contentModificationDate
            return Note(id: file.lastPathComponent, text: text, modified: modified ?? .distantPast)
        }
        sort()
    }

    /// A new, empty note in the least used ink. It gets a file the first time it's saved.
    func makeNote() -> Note {
        let uses = Dictionary(grouping: notes, by: \.ink).mapValues(\.count)
        let ink = Ink.allCases.min { uses[$0, default: 0] < uses[$1, default: 0] }!
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        var date = Date.now
        var id: String
        repeat {
            id = "\(formatter.string(from: date))-\(ink.rawValue).txt"
            date += 1
        } while FileManager.default.fileExists(atPath: url(for: id).path)
        return Note(id: id, text: "", modified: .now)
    }

    func note(id: String) -> Note? { notes.first { $0.id == id } }

    func save(_ note: Note) throws {
        // Atomic, so a crash mid-write leaves the previous version in place.
        try Data(note.text.utf8).write(to: url(for: note.id), options: .atomic)
        var saved = note
        saved.modified = .now
        notes.removeAll { $0.id == note.id }
        notes.append(saved)
        sort()
    }

    /// Moves the file to the Trash, so it can be put back.
    func trash(id: String) throws {
        try FileManager.default.trashItem(at: url(for: id), resultingItemURL: nil)
        notes.removeAll { $0.id == id }
    }

    /// Removes the file of a note that has nothing in it.
    func discardIfBlank(id: String) {
        guard let note = note(id: id), note.isBlank else { return }
        try? FileManager.default.removeItem(at: url(for: id))
        notes.removeAll { $0.id == id }
    }

    /// Notes that contain every word of the query, in any order.
    func search(_ query: String) -> [Note] {
        let words = query.split(whereSeparator: \.isWhitespace)
        return notes.filter { note in words.allSatisfy { note.text.localizedStandardContains($0) } }
    }

    private func url(for id: String) -> URL { directory.appending(path: id, directoryHint: .notDirectory) }

    private func sort() { notes.sort { ($0.modified, $0.id) > ($1.modified, $1.id) } }
}
