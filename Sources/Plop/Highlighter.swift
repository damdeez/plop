import AppKit

/// Colors notes the way a code editor would. Every rule stays within one line,
/// so an edit only needs its own lines colored again.
enum Highlighter {
    enum Kind: CaseIterable { case number, marker, keyword, string, key, comment, heading, done, link }

    /// Later rules win where they overlap.
    private static let rules: [(Kind, NSRegularExpression)] = [
        (.number, regex(#"\b\d+(?:[.,:]\d+)*\b"#)),
        (.marker, regex(#"^[ \t]*(?:[-*+•]|\d+[.)])(?=[ \t])(?:[ \t]+\[ \])?"#)),
        (.keyword, regex(#"\b(?:TODO|FIXME|NOTE|XXX)\b"#)),
        (.string, regex(#""[^"\n]*"|`[^`\n]+`"#)),
        (.key, regex(#""[^"\n]*"(?=[ \t]*:)"#)),
        // Not the // in a web address, which has no space before it.
        (.comment, regex(#"(?:^|(?<=[ \t]))//.*$"#)),
        (.heading, regex(#"^#+[ \t].*$"#)),
        (.done, regex(#"^[ \t]*(?:[-*+•]|\d+[.)])[ \t]+\[[xX]\].*$"#)),
        (.link, regex(WebLink.pattern)),
    ]

    static func spans(in text: String, range: NSRange) -> [(kind: Kind, range: NSRange)] {
        rules.flatMap { kind, regex in
            regex.matches(in: text, range: range).map { (kind, $0.range) }
        }
    }

    static func apply(to storage: NSTextStorage, range: NSRange, fontSize: CGFloat) {
        storage.addAttributes([.foregroundColor: Theme.text, .font: Theme.font(size: fontSize)], range: range)
        storage.removeAttribute(.strikethroughStyle, range: range)
        for (kind, range) in spans(in: storage.string, range: range) {
            storage.addAttribute(.foregroundColor, value: Theme.color(for: kind), range: range)
            switch kind {
            case .heading:
                storage.addAttribute(.font, value: Theme.font(size: fontSize, weight: .bold), range: range)
            case .done:
                storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: range)
            default: break
            }
        }
    }

    private static func regex(_ pattern: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: .anchorsMatchLines)
    }
}
