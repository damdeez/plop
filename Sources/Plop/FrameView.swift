import AppKit

/// The window's content: a frame in the note's color, holding the title bar and the sheet.
final class FrameView: NSView {
    let editor: EditorView
    let titleButton = TitleBarButton()
    let listButton = TitleBarButton()
    let dictationButton = TitleBarButton()
    let settingsButton = TitleBarButton()
    let savedMark = NSImageView()

    var noteColor = NoteColor.cobalt {
        didSet {
            guard noteColor != oldValue || layer?.backgroundColor == nil else { return }
            if window?.isVisible == true, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                let fade = CABasicAnimation(keyPath: "backgroundColor")
                fade.fromValue = layer?.presentation()?.backgroundColor ?? layer?.backgroundColor
                fade.duration = 0.22
                layer?.add(fade, forKey: "noteColor")
            }
            showNoteColor()
        }
    }

    /// Only changes the sheet. The window has to be in dark mode for the text on it to be readable.
    var isMidnight = false {
        didSet {
            editor.isMidnight = isMidnight
            showNoteColor()
        }
    }

    var title = "" {
        didSet {
            style(titleButton, title, weight: .semibold)
            needsLayout = true
        }
    }

    /// A checkmark beside the title. VoiceOver skips it, as it would come up after every pause.
    var showsSavedMark = false {
        didSet {
            guard showsSavedMark != oldValue else { return }
            let opacity = savedMark.layer?.presentation()?.opacity
            savedMark.alphaValue = showsSavedMark ? 1 : 0
            guard window?.isVisible == true, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = opacity ?? (oldValue ? 1 : 0)
            fade.duration = 0.22
            savedMark.layer?.add(fade, forKey: "saved")
        }
    }

    var isListening = false { didSet { showDictationButton() } }

    /// The note list or the settings, whichever is open.
    var panel: PanelView? {
        didSet {
            oldValue?.removeFromSuperview()
            if let panel { addSubview(panel) }
            needsLayout = true
            if let window, window.isKeyWindow { showPanelCursor(at: window.mouseLocationOutsideOfEventStream) }
        }
    }
    var onClickOutsidePanel: (() -> Void)?

    init(editor: EditorView) {
        self.editor = editor
        super.init(frame: .zero)
        wantsLayer = true
        for button in [titleButton, listButton, dictationButton, settingsButton] {
            button.isBordered = false
            button.setButtonType(.momentaryChange)
            button.lineBreakMode = .byTruncatingTail
            button.refusesFirstResponder = true
            addSubview(button)
        }
        titleButton.alignment = .left
        titleButton.toolTip = "Show all notes"
        listButton.wantsLayer = true
        listButton.layer?.cornerRadius = 6
        showDictationButton()
        dictationButton.isHidden = !Dictation.isAvailable
        style(settingsButton, symbol: "gearshape.fill", label: "Settings")
        savedMark.image = NSImage(systemSymbolName: "checkmark", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 10, weight: .bold))
        savedMark.wantsLayer = true
        savedMark.alphaValue = 0
        savedMark.setAccessibilityElement(false)
        addSubview(savedMark)
        showNoteColor()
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
        let listWidth = ceil(listButton.attributedTitle.size().width) + 18
        settingsButton.frame = NSRect(x: bounds.width - 24 - 10, y: y, width: 24, height: height)
        dictationButton.frame = settingsButton.frame.offsetBy(dx: -28, dy: 0)
        let icons = dictationButton.isHidden ? settingsButton : dictationButton
        listButton.frame = NSRect(x: icons.frame.minX - listWidth - 8, y: y, width: listWidth, height: height)
        // Only as wide as its text, which leaves the rest of the bar for dragging the window.
        let titleWidth = ceil(titleButton.attributedTitle.size().width) + 6
        // The checkmark's space is always kept free, so a long title doesn't move when it shows.
        let markWidth: CGFloat = 14
        let room = max(0, listButton.frame.minX - left - 16 - markWidth)
        titleButton.frame = NSRect(x: left, y: y, width: min(titleWidth, room), height: height)
        savedMark.frame = NSRect(x: titleButton.frame.maxX, y: y, width: markWidth, height: height)
        editor.frame = NSRect(x: 0, y: bar, width: bounds.width, height: bounds.height - bar)

        if let panel {
            let width = min(panel.maxWidth, bounds.width - 32)
            let available = bounds.height - bar - 16
            let x = panel.placement == .center ? ((bounds.width - width) / 2).rounded() : bounds.width - width - 10
            panel.frame = NSRect(x: x, y: bar + 8, width: width, height: min(panel.preferredHeight, available))
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        // The checkmark is only there to look at. The bar around it drags the window.
        if hit === savedMark { return self }
        // While a panel is open, a click on the sheet closes it instead of moving the cursor.
        if let panel, let hit, !hit.isDescendant(of: panel), hit.isDescendant(of: editor) { return self }
        return hit
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        guard trackingAreas.isEmpty else { return }
        addTrackingArea(
            NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    override func mouseMoved(with event: NSEvent) { showPanelCursor(at: event.locationInWindow) }

    /// While a panel is open, everything has the arrow except a field to type in, which shows its own cursor.
    private func showPanelCursor(at windowPoint: NSPoint) {
        guard panel != nil, let hit = superview?.hitTest(windowPoint) else { return }
        for view in sequence(first: hit, next: \.superview).prefix(while: { $0 !== self }) {
            if (view as? NSTextField)?.isEditable == true { return }
        }
        NSCursor.arrow.set()
    }

    override func mouseDown(with event: NSEvent) {
        if panel != nil { onClickOutsidePanel?() } else { super.mouseDown(with: event) }
    }

    private func showNoteColor() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = noteColor.frame(isMidnight: isMidnight).cgColor
            listButton.layer?.backgroundColor = noteColor.buttonFill.cgColor
        }
        editor.noteColor = noteColor
        style(titleButton, title, weight: .semibold)
        style(listButton, "All notes ⌘B", weight: .regular)
        let title = NSMutableAttributedString(attributedString: listButton.attributedTitle)
        title.addAttribute(
            .font, value: Theme.font(size: 12, weight: .semibold),
            range: (title.string as NSString).range(of: "All notes"))
        listButton.attributedTitle = title
        for button in [dictationButton, settingsButton] { button.contentTintColor = noteColor.text }
        savedMark.contentTintColor = noteColor.text
    }

    /// A layer's color doesn't follow light and dark mode by itself.
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        showNoteColor()
    }

    private func showDictationButton() {
        if isListening {
            style(dictationButton, symbol: "stop.circle.fill", label: "Stop dictation")
        } else {
            style(dictationButton, symbol: "mic.fill", label: "Start dictation")
        }
    }

    private func style(_ button: NSButton, symbol: String, label: String) {
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        button.image = image?.withSymbolConfiguration(.init(pointSize: 13, weight: .regular))
        button.imagePosition = .imageOnly
        button.contentTintColor = noteColor.text
        button.toolTip = label
    }

    private func style(_ button: NSButton, _ text: String, weight: NSFont.Weight) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        paragraph.alignment = button.alignment
        button.attributedTitle = NSAttributedString(
            string: text,
            attributes: [
                .font: Theme.font(size: 12, weight: weight), .foregroundColor: noteColor.text,
                .paragraphStyle: paragraph,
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
