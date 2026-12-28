import AppKit

/// Line numbers, drawn straight onto the note's ink. The cursor's line stands out.
final class GutterView: NSView {
    var font = Theme.font(size: 15) { didSet { needsDisplay = true } }

    private unowned let textView: NSTextView
    /// Where each line starts, as UTF-16 offsets.
    private var lineStarts = [0]

    init(textView: NSTextView) {
        self.textView = textView
        super.init(frame: .zero)
        clipsToBounds = true
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { fatalError("Not used") }

    override var isFlipped: Bool { true }

    var preferredWidth: CGFloat {
        let digits = max(2, String(lineStarts.count).count)
        return ceil(CGFloat(digits) * ("0" as NSString).size(withAttributes: [.font: font]).width + 18)
    }

    func updateLines() {
        lineStarts = Self.lineStarts(in: textView.string)
        needsDisplay = true
    }

    nonisolated static func lineStarts(in string: String) -> [Int] {
        let text = string as NSString
        var starts = [0]
        var index = 0
        while index < text.length {
            var end = 0
            var contentsEnd = 0
            text.getLineStart(nil, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: index, length: 0))
            if contentsEnd < end { starts.append(end) }
            index = end
        }
        return starts
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let layoutManager = textView.layoutManager, let container = textView.textContainer else { return }
        let length = (textView.string as NSString).length
        let origin = textView.textContainerOrigin
        let visible = textView.visibleRect.offsetBy(dx: -origin.x, dy: -origin.y)
        let glyphs = layoutManager.glyphRange(forBoundingRect: visible, in: container)
        let characters = layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        let quiet: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: Theme.onInkQuiet]
        let strong: [NSAttributedString.Key: Any] = [
            .font: Theme.font(size: font.pointSize, weight: .bold), .foregroundColor: Theme.onInk,
        ]
        let caret = textView.selectedRange().location
        let caretLine = lineStarts.partitioningIndex { $0 > caret } - 1

        // The last line that starts at or before the first visible character.
        var line = lineStarts.partitioningIndex { $0 > characters.location } - 1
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

extension Array {
    /// The first index whose element matches, in an array where matches all come last.
    func partitioningIndex(where matches: (Element) -> Bool) -> Int {
        var low = 0
        var high = count
        while low < high {
            let middle = (low + high) / 2
            if matches(self[middle]) { high = middle } else { low = middle + 1 }
        }
        return low
    }
}
