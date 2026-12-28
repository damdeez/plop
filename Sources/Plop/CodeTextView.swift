import AppKit

/// The text view inside the editor. It knows about lists, checkboxes and links.
final class CodeTextView: NSTextView {
    var openLink: (URL) -> Void = { NSWorkspace.shared.open($0) }

    private var text: NSString { textStorage?.mutableString ?? "" }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard string.isEmpty, let font else { return }
        let origin = textContainerOrigin
        ("Start typing. It saves itself." as NSString).draw(
            at: NSPoint(x: origin.x + (textContainer?.lineFragmentPadding ?? 0), y: origin.y),
            withAttributes: [.font: font, .foregroundColor: Theme.dimText])
    }

    /// Continues a list, or keeps the indentation of the current line. An empty item ends the list.
    override func insertNewline(_ sender: Any?) {
        let selection = selectedRange()
        let line = contentRange(ofLineAt: selection.location)
        let caret = selection.location - line.location
        if let item = ListItem(text.substring(with: line)), caret >= item.contentStart {
            if item.isEmpty, selection.length == 0 {
                insertText("", replacementRange: line)
            } else {
                insertText("\n" + item.next, replacementRange: selection)
            }
            return
        }
        let beforeCaret = text.substring(with: NSRange(location: line.location, length: caret))
        let indent = String(beforeCaret.prefix { $0 == " " || $0 == "\t" })
        insertText("\n" + indent, replacementRange: selection)
    }

    // MARK: Checkboxes

    /// Checks the items on the selected lines, or unchecks them if they're all checked already.
    @objc func toggleCheckboxes(_ sender: Any?) {
        let boxes = boxes(in: selectedRange())
        let check = boxes.contains { !$0.isChecked }
        setBoxes(boxes.map(\.position), checked: check)
    }

    override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(toggleCheckboxes) { return !boxes(in: selectedRange()).isEmpty }
        return super.validateUserInterfaceItem(item)
    }

    private func boxes(in range: NSRange) -> [(position: Int, isChecked: Bool)] {
        var boxes: [(position: Int, isChecked: Bool)] = []
        var location = range.location
        repeat {
            let line = contentRange(ofLineAt: location)
            if let item = ListItem(text.substring(with: line)), let box = item.box {
                boxes.append((line.location + box, item.isChecked))
            }
            let next = text.lineRange(for: line).upperBound
            guard next > location else { break }
            location = next
        } while location < range.upperBound
        return boxes
    }

    private func setBoxes(_ positions: [Int], checked: Bool) {
        let ranges = positions.map { NSRange(location: $0, length: 1) }
        let mark = checked ? "x" : " "
        // The usual way to edit from code, so it can be undone and gets saved.
        guard !ranges.isEmpty,
            shouldChangeText(inRanges: ranges.map(NSValue.init), replacementStrings: ranges.map { _ in mark })
        else { return }
        let selection = selectedRange()
        breakUndoCoalescing()
        textStorage?.beginEditing()
        for range in ranges { textStorage?.replaceCharacters(in: range, with: mark) }
        textStorage?.endEditing()
        didChangeText()
        breakUndoCoalescing()
        // Nothing changed length, so the cursor can stay where it was.
        setSelectedRange(selection)
    }

    // MARK: Mouse

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        if modifiers.isEmpty, let box = box(at: point) {
            setBoxes([box.position], checked: !box.isChecked)
        } else if modifiers == .command, let link = link(at: point) {
            openLink(link)
        } else {
            super.mouseDown(with: event)
        }
    }

    /// Whether the mouse is over the text and not something on top of it, like a panel.
    /// AppKit tells a view about the mouse either way, and a text view then shows its own cursor.
    func isUncovered(at windowPoint: NSPoint) -> Bool {
        guard let frame = window?.contentView?.superview else { return false }
        return frame.hitTest(windowPoint)?.isDescendant(of: self) == true
    }

    override func cursorUpdate(with event: NSEvent) {
        if isUncovered(at: event.locationInWindow) { super.cursorUpdate(with: event) }
    }

    override func mouseMoved(with event: NSEvent) {
        guard isUncovered(at: event.locationInWindow) else { return }
        super.mouseMoved(with: event)
        updateCursor(at: event.locationInWindow, modifiers: event.modifierFlags)
    }

    override func flagsChanged(with event: NSEvent) {
        super.flagsChanged(with: event)
        guard let window else { return }
        let point = window.mouseLocationOutsideOfEventStream
        guard isUncovered(at: point) else { return }
        if !updateCursor(at: point, modifiers: event.modifierFlags) { NSCursor.iBeam.set() }
    }

    @discardableResult
    private func updateCursor(at windowPoint: NSPoint, modifiers: NSEvent.ModifierFlags) -> Bool {
        let point = convert(windowPoint, from: nil)
        let isClickable = modifiers.contains(.command) ? link(at: point) != nil : box(at: point) != nil
        if isClickable { NSCursor.pointingHand.set() }
        return isClickable
    }

    func box(at point: NSPoint) -> (position: Int, isChecked: Bool)? {
        guard let index = characterIndex(under: point) else { return nil }
        // The brackets count too.
        return boxes(in: NSRange(location: index, length: 0)).first { abs($0.position - index) <= 1 }
    }

    func link(at point: NSPoint) -> URL? {
        guard let index = characterIndex(under: point) else { return nil }
        let line = contentRange(ofLineAt: index)
        return WebLink.url(in: text.substring(with: line), at: index - line.location)
    }

    /// The character drawn at a point. Nil in the empty space around the text.
    private func characterIndex(under point: NSPoint) -> Int? {
        guard let layoutManager, let textContainer, text.length > 0 else { return nil }
        let origin = textContainerOrigin
        let inContainer = NSPoint(x: point.x - origin.x, y: point.y - origin.y)
        let glyph = layoutManager.glyphIndex(for: inContainer, in: textContainer)
        let bounds = layoutManager.boundingRect(
            forGlyphRange: NSRange(location: glyph, length: 1), in: textContainer)
        guard bounds.contains(inContainer) else { return nil }
        return layoutManager.characterIndexForGlyph(at: glyph)
    }

    /// The line at a position, without its line break.
    private func contentRange(ofLineAt location: Int) -> NSRange {
        var start = 0
        var contentsEnd = 0
        text.getLineStart(&start, end: nil, contentsEnd: &contentsEnd, for: NSRange(location: location, length: 0))
        return NSRange(location: start, length: contentsEnd - start)
    }
}
