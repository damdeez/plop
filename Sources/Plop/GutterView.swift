import AppKit

/// Line numbers, drawn straight onto the note's color. The cursor's line stands out.
final class GutterView: NSView {
    var font = Theme.font(size: 15) { didSet { needsDisplay = true } }

    var noteColor = NoteColor.cobalt { didSet { needsDisplay = true } }

    private unowned let textView: NSTextView
    /// Where each line starts, as UTF-16 offsets.
    private var lineStarts = [0]

    init(textView: NSTextView) {
        self.textView = textView
        super.init(frame: .zero)
        clipsToBounds = true
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    override var isFlipped: Bool { true }

    var preferredWidth: CGFloat {
        let digits = max(2, String(lineStarts.count).count)
        return ceil(CGFloat(digits) * ("0" as NSString).size(withAttributes: [.font: font]).width + 18)
    }

    func updateLines() {
        lineStarts = textView.string.lineStarts
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let layoutManager = textView.layoutManager, let container = textView.textContainer else { return }
        let length = (textView.string as NSString).length
        let origin = textView.textContainerOrigin
        let visible = textView.visibleRect.offsetBy(dx: -origin.x, dy: -origin.y)
        let glyphs = layoutManager.glyphRange(forBoundingRect: visible, in: container)
        let characters = layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        let quiet: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: noteColor.quietText]
        let strong: [NSAttributedString.Key: Any] = [
            .font: Theme.font(size: font.pointSize, weight: .bold), .foregroundColor: noteColor.text,
        ]
        let caret = textView.selectedRange().location
        let caretLine = lineStarts.lastIndex(notAfter: caret)

        // The last line that starts at or before the first visible character.
        var line = lineStarts.lastIndex(notAfter: characters.location)
        while line < lineStarts.count, lineStarts[line] <= characters.upperBound {
            let start = lineStarts[line]
            let fragment: NSRect
            if start < length {
                let glyph = layoutManager.glyphIndexForCharacter(at: start)
                fragment = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            } else {
                // The empty last line has no glyphs of its own.
                fragment = layoutManager.extraLineFragmentRect
            }
            let y = convert(NSPoint(x: 0, y: fragment.minY + origin.y), from: textView).y
            let attributes = line == caretLine ? strong : quiet
            let number = String(line + 1) as NSString
            let width = number.size(withAttributes: attributes).width
            number.draw(at: NSPoint(x: bounds.maxX - width - 9, y: y), withAttributes: attributes)
            line += 1
        }
    }
}
