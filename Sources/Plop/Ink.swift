/// The colour of a note's frame. The name is part of the note's file name.
enum Ink: String, CaseIterable {
    case cobalt, raspberry, pine, violet, rust, teal

    /// Dark enough that white text on it stays readable (at least 4.5:1).
    var hex: Int {
        switch self {
        case .cobalt: 0x2F5BD8
        case .raspberry: 0xBF2A5C
        case .pine: 0x1F7655
        case .violet: 0x7A45C9
        case .rust: 0xAD4518
        case .teal: 0x0F7083
        }
    }

    /// Reads the ink from a name like `2026-12-27-170422-teal.txt`. Files from elsewhere
    /// get one worked out from their name, so it's the same every time.
    init(noteID: String) {
        let name = noteID.split(separator: ".").first?.split(separator: "-").last.map(String.init) ?? ""
        let sum = noteID.utf8.reduce(0) { $0 + Int($1) }
        self = Ink(rawValue: name) ?? Self.allCases[sum % Self.allCases.count]
    }
}
