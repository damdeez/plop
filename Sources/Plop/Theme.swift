import AppKit

extension NoteColor {
    var nsColor: NSColor { .adaptive(light: lightHex, dark: darkHex) }

    /// Fills the frame. The editor's color goes along with the sheet.
    func frame(isMidnight: Bool) -> NSColor { self == .editor ? Theme.sheet(isMidnight: isMidnight) : nsColor }

    /// Text on the color.
    var text: NSColor { self == .editor ? Theme.text : .white }
    var quietText: NSColor { self == .editor ? Theme.dimText : .white.withAlphaComponent(0.72) }

    /// Behind a button on the color. Darker, because lighter would make white text harder to read.
    var buttonFill: NSColor { self == .editor ? selection : .black.withAlphaComponent(0.22) }

    /// Fills the selected row in the list. The sheet's color would hardly show there.
    var rowSelection: NSColor { self == .editor ? selection : nsColor }

    /// Bright enough to see on the sheet, for the text cursor.
    var caret: NSColor {
        if self == .editor { return Theme.text }
        let color = NSColor(hex: lightHex)
        return .adaptive(light: color, dark: color.blended(withFraction: 0.5, of: .white)!)
    }

    var selection: NSColor {
        if self == .editor { return .adaptive(light: 0xDAD5E4, dark: 0x4B4659) }
        let color = NSColor(hex: lightHex)
        return .adaptive(
            light: color.blended(withFraction: 0.76, of: .white)!,
            dark: color.blended(withFraction: 0.35, of: NSColor(hex: NoteColor.editor.darkHex))!)
    }
}

/// What someone can pick in Settings.
enum ThemeChoice: String, CaseIterable {
    /// Light or dark, along with the Mac.
    case auto
    case light, dark
    /// Dark mode with a darker sheet.
    case midnight

    var name: String { rawValue.capitalized }

    /// For the window. Nil leaves it to the Mac.
    var appearance: NSAppearance? {
        switch self {
        case .auto: nil
        case .light: NSAppearance(named: .aqua)
        case .dark, .midnight: NSAppearance(named: .darkAqua)
        }
    }
}

enum Theme {
    static let sheet = NoteColor.editor.nsColor
    /// The sheet in the Midnight theme. Everything else in it is the same as in dark mode.
    static let midnightSheet = NSColor(hex: 0x121116)
    static let text = NSColor.adaptive(light: 0x27242F, dark: 0xE9E6F0)
    static let dimText = NSColor.adaptive(light: 0x6C6778, dark: 0x9C96AB)
    static let panel = NSColor.adaptive(light: 0xF3F1F7, dark: 0x302D3A)
    static let panelEdge = NSColor.adaptive(light: 0xCBC6D6, dark: 0x4B4659)

    static func sheet(isMidnight: Bool) -> NSColor { isMidnight ? midnightSheet : sheet }

    static func color(for kind: Highlighter.Kind) -> NSColor {
        switch kind {
        case .number: .adaptive(light: 0x9A5B00, dark: 0xE8B45A)
        case .marker: .adaptive(light: 0xB02A6B, dark: 0xF08BB4)
        case .keyword: .adaptive(light: 0xC03A12, dark: 0xFF9670)
        case .string: .adaptive(light: 0x2E7434, dark: 0x9CCF8A)
        case .key: .adaptive(light: 0x6B45BF, dark: 0xB7A4F5)
        case .link: .adaptive(light: 0x1B62C4, dark: 0x7DB8F7)
        case .heading: text
        case .comment, .done: dimText
        }
    }

    static func font(size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
        .monospacedSystemFont(ofSize: size, weight: weight)
    }
}

extension NSColor {
    convenience init(hex: Int) {
        self.init(
            srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    static func adaptive(light: Int, dark: Int) -> NSColor {
        adaptive(light: NSColor(hex: light), dark: NSColor(hex: dark))
    }

    static func adaptive(light: NSColor, dark: NSColor) -> NSColor {
        NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light }
    }
}
