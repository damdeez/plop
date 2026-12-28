import Foundation

/// The color of a note's frame. The name is part of the note's file name.
enum NoteColor: String, CaseIterable {
    case cobalt, raspberry, pine, violet, rust, teal
    /// The same as the sheet, so the whole window is one color.
    case editor

    /// The ones a note can get without anyone choosing. Adding to these changes the color of notes from elsewhere.
    static let automatic: [NoteColor] = [.cobalt, .raspberry, .pine, .violet, .rust, .teal]

    /// In light mode. The text on it has to stay readable (at least 4.5:1), in dark mode too.
    var lightHex: Int {
        switch self {
        case .cobalt: 0x2F5BD8
        case .raspberry: 0xBF2A5C
        case .pine: 0x1F7655
        case .violet: 0x7A45C9
        case .rust: 0xAD4518
        case .teal: 0x0F7083
        case .editor: 0xFDFCFF
        }
    }

    var darkHex: Int { self == .editor ? 0x23212B : lightHex }

    /// What the color is called in the menu.
    var name: String { rawValue.capitalized }

    /// Reads the color from a name like `2026-12-27-170422-teal.txt`. Files from elsewhere
    /// get one worked out from their name, so it's the same every time.
    init(noteID: String) {
        let sum = noteID.utf8.reduce(0) { $0 + Int($1) }
        self = Self.named(in: noteID) ?? Self.automatic[sum % Self.automatic.count]
    }

    /// The same file name with this color at the end, in place of any it had.
    /// - Parameter copy: Above 1, a number to tell it apart from a note that has the name already.
    func noteID(replacingColorIn noteID: String, copy: Int = 1) -> String {
        var stem = (noteID as NSString).deletingPathExtension
        if let old = Self.named(in: noteID) { stem.removeLast(old.rawValue.count + 1) }
        if copy > 1 { stem += "-\(copy)" }
        return "\(stem)-\(rawValue).txt"
    }

    private static func named(in noteID: String) -> NoteColor? {
        let stem = (noteID as NSString).deletingPathExtension
        return allCases.first { stem.hasSuffix("-\($0.rawValue)") }
    }
}
