import Foundation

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
        notes = files.compactMap { $0.pathExtension == "txt" ? read($0) : nil }
        sort()
    }

    /// Reads one note again.
    /// - Returns: The note as it is now, or nil if its file is gone or isn't text anymore.
    @discardableResult
    func refresh(id: String) -> Note? {
        let latest = read(url(for: id))
        notes.removeAll { $0.id == id }
        if let latest {
            notes.append(latest)
            sort()
        }
        return latest
    }

    private func read(_ file: URL) -> Note? {
        guard let data = try? Data(contentsOf: file), let text = String(data: data, encoding: .utf8) else { return nil }
        // Read through a fresh URL: resource values are cached on the instance.
        let modified =
            (try? URL(fileURLWithPath: file.path).resourceValues(forKeys: [.contentModificationDateKey]))?
            .contentModificationDate
        return Note(id: file.lastPathComponent, text: text, modified: modified ?? .distantPast)
    }

    /// A new, empty note in the least used color. It gets a file the first time it's saved.
    func makeNote() -> Note {
        let uses = Dictionary(grouping: notes, by: \.color).mapValues(\.count)
        let color = NoteColor.automatic.min { uses[$0, default: 0] < uses[$1, default: 0] }!
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        var date = Date.now
        var id: String
        repeat {
            id = "\(formatter.string(from: date))-\(color.rawValue).txt"
            date += 1
        } while FileManager.default.fileExists(atPath: url(for: id).path)
        return Note(id: id, text: "", modified: .now)
    }

    func note(id: String) -> Note? { notes.first { $0.id == id } }

    /// Writes a note to its file. If another app has changed that file, it's left alone and the note
    /// gets a new one, so both versions are kept.
    /// - Returns: The note as it was saved, which may be under a new name.
    @discardableResult
    func save(_ note: Note) throws -> Note {
        let isTaken = hasUnreadChanges(id: note.id)
        let id = isTaken ? unusedID(for: note.color, basedOn: note.id) : note.id
        // Atomic, so a crash mid-write leaves the previous version in place.
        try Data(note.text.utf8).write(to: url(for: id), options: .atomic)
        if isTaken { refresh(id: note.id) }
        let saved = Note(id: id, text: note.text, modified: .now)
        notes.removeAll { $0.id == id }
        notes.append(saved)
        sort()
        return saved
    }

    /// Whether a file has something in it that isn't in `notes`, because another app put it there.
    private func hasUnreadChanges(id: String) -> Bool {
        guard FileManager.default.fileExists(atPath: url(for: id).path) else { return false }
        guard let known = note(id: id), let onDisk = read(url(for: id)) else { return true }
        return Data(known.text.utf8) != Data(onDisk.text.utf8)
    }

    /// Gives a note another color, which renames its file if it has one.
    /// - Returns: The note under its new name.
    func changeColor(of note: Note, to color: NoteColor) throws -> Note {
        guard note.color != color else { return note }
        let id = unusedID(for: color, basedOn: note.id)
        let renamed = Note(id: id, text: note.text, modified: note.modified)
        if let index = notes.firstIndex(where: { $0.id == note.id }) {
            // Fails rather than replace a file that turned up in the meantime.
            try FileManager.default.moveItem(at: url(for: note.id), to: url(for: id))
            notes[index] = Note(id: id, text: notes[index].text, modified: notes[index].modified)
        }
        return renamed
    }

    /// The same name with this color, and a number if there's already a file called that.
    private func unusedID(for color: NoteColor, basedOn id: String) -> String {
        var copy = 1
        var unused = color.noteID(replacingColorIn: id)
        while FileManager.default.fileExists(atPath: url(for: unused).path) {
            copy += 1
            unused = color.noteID(replacingColorIn: id, copy: copy)
        }
        return unused
    }

    /// Moves the file to the Trash, so it can be put back.
    func trash(id: String) throws {
        try FileManager.default.trashItem(at: url(for: id), resultingItemURL: nil)
        notes.removeAll { $0.id == id }
    }

    /// Removes the file of a note that has nothing in it.
    func discardIfBlank(id: String) {
        // Looks at the file again, since another app may have written to it.
        guard note(id: id)?.isBlank == true, refresh(id: id)?.isBlank == true else { return }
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
