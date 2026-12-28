import AppKit

/// The window's content: a frame in the note's color, holding the title bar and the sheet.
final class FrameView: NSView {
    let editor: EditorView
    let titleButton = TitleBarButton()
    let listButton = TitleBarButton()

    var noteColor = NoteColor.cobalt {
        didSet {
            guard noteColor != oldValue || layer?.backgroundColor == nil else { return }
            if window?.isVisible == true, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                let fade = CABasicAnimation(keyPath: "backgroundColor")
                fade.fromValue = layer?.presentation()?.backgroundColor ?? layer?.backgroundColor
                fade.duration = 0.22
                layer?.add(fade, forKey: "noteColor")
            }
            layer?.backgroundColor = noteColor.nsColor.cgColor
            editor.noteColor = noteColor
        }
    }

    var title = "" {
        didSet {
            style(titleButton, title, weight: .semibold, color: Theme.onNoteColor)
            needsLayout = true
        }
    }

    /// The open note list, if there is one.
    var list: NoteListView? {
        didSet {
            oldValue?.removeFromSuperview()
            if let list { addSubview(list) }
            needsLayout = true
        }
    }
    var onClickOutsideList: (() -> Void)?

    init(editor: EditorView) {
        self.editor = editor
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = noteColor.nsColor.cgColor
        editor.noteColor = noteColor
        for button in [titleButton, listButton] {
            button.isBordered = false
            button.setButtonType(.momentaryChange)
            button.lineBreakMode = .byTruncatingTail
            button.refusesFirstResponder = true
            addSubview(button)
        }
        titleButton.alignment = .left
        titleButton.toolTip = "Show all notes"
        style(listButton, "All notes  ⌘B", weight: .regular, color: Theme.onNoteColor)
        addSubview(editor)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        let bar = max(safeAreaInsets.top, 28)
        let height: CGFloat = 20
        let y = ((bar - height) / 2).rounded()
        // In full screen the window buttons are gone, so the title moves over.
        let fullScreen = window?.styleMask.contains(.fullScreen) == true
        let left: CGFloat = fullScreen ? 16 : 82
        let listWidth = ceil(listButton.attributedTitle.size().width) + 6
        listButton.frame = NSRect(x: bounds.width - listWidth - 12, y: y, width: listWidth, height: height)
        // Only as wide as its text, which leaves the rest of the bar for dragging the window.
        let titleWidth = ceil(titleButton.attributedTitle.size().width) + 6
        let room = max(0, listButton.frame.minX - left - 16)
        titleButton.frame = NSRect(x: left, y: y, width: min(titleWidth, room), height: height)
        editor.frame = NSRect(x: 0, y: bar, width: bounds.width, height: bounds.height - bar)

        if let list {
            let width = min(520, bounds.width - 32)
            let available = bounds.height - bar - 24
            list.frame = NSRect(
                x: ((bounds.width - width) / 2).rounded(), y: bar + 8, width: width,
                height: min(list.preferredHeight, available))
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        // While the list is open, a click on the sheet closes it instead of moving the cursor.
        if let list, let hit, !hit.isDescendant(of: list), hit.isDescendant(of: editor) { return self }
        return hit
    }

    override func mouseDown(with event: NSEvent) {
        if list != nil { onClickOutsideList?() } else { super.mouseDown(with: event) }
    }

    private func style(_ button: NSButton, _ text: String, weight: NSFont.Weight, color: NSColor) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        button.attributedTitle = NSAttributedString(
            string: text,
            attributes: [
                .font: Theme.font(size: 12, weight: weight), .foregroundColor: color, .paragraphStyle: paragraph,
            ])
    }
}

/// A button in the title bar. Dragging it moves the window, like the rest of the bar.
final class TitleBarButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        let start = event.locationInWindow
        while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            let point = next.locationInWindow
            if next.type == .leftMouseUp {
                if bounds.contains(convert(point, from: nil)) { sendAction(action, to: target) }
                return
            }
            // A few points of movement is still a click.
            if hypot(point.x - start.x, point.y - start.y) > 3 {
                window.performDrag(with: event)
                return
            }
        }
    }
}
