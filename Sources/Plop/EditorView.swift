import AppKit

/// A plain-text editor with line numbers beside it.
final class EditorView: NSView, NSTextViewDelegate, @preconcurrency NSTextStorageDelegate {
    var onChange: (() -> Void)?

    var noteColor = NoteColor.cobalt {
        didSet {
            gutter.noteColor = noteColor
            textView.insertionPointColor = noteColor.caret
            textView.selectedTextAttributes = [.backgroundColor: noteColor.selection]
        }
    }

    var isMidnight = false {
        didSet {
            textView.backgroundColor = Theme.sheet(isMidnight: isMidnight)
            scrollView.backgroundColor = Theme.sheet(isMidnight: isMidnight)
        }
    }

    let textView: CodeTextView
    private let scrollView = NSScrollView()
    private let gutter: GutterView
    private let storage = NSTextStorage()
    private let layoutManager = EditLayoutManager()

    static let fontSizes: ClosedRange<CGFloat> = 9...32
    var fontSize: CGFloat { didSet { applyFont() } }

    init(fontSize: CGFloat) {
        self.fontSize = fontSize

        // TextKit 1, because the gutter needs line positions from a layout manager.
        layoutManager.allowsNonContiguousLayout = true
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        layoutManager.addTextContainer(container)
        storage.addLayoutManager(layoutManager)
        textView = CodeTextView(frame: .zero, textContainer: container)
        gutter = GutterView(textView: textView)
        super.init(frame: .zero)

        configureTextView()
        configureScrollView()
        addSubview(scrollView)
        addSubview(gutter)
        applyFont()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    /// Turns off everything that would change what was typed.
    private func configureTextView() {
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isAutomaticTextCompletionEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isGrammarCheckingEnabled = false
        textView.smartInsertDeleteEnabled = false
        textView.inlinePredictionType = .no
        textView.limitWritingTools()
        textView.backgroundColor = Theme.sheet
        textView.textContainerInset = NSSize(width: 8, height: 12)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = .width
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.setAccessibilityLabel("Note")
        textView.delegate = self
        storage.delegate = self
    }

    private func configureScrollView() {
        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.backgroundColor = Theme.sheet
        scrollView.contentView.postsBoundsChangedNotifications = true
        textView.postsFrameChangedNotifications = true
        for (name, object) in [
            (NSView.boundsDidChangeNotification, scrollView.contentView as NSView),
            (NSView.frameDidChangeNotification, textView as NSView),
        ] {
            NotificationCenter.default.addObserver(self, selector: #selector(redrawGutter), name: name, object: object)
        }

        // The sheet's corner, where the title bar and the gutter meet.
        scrollView.wantsLayer = true
        scrollView.layer?.cornerRadius = 10
        scrollView.layer?.maskedCorners = .layerMinXMinYCorner
        scrollView.layer?.masksToBounds = true
    }

    /// Shows another note. Undo history belongs to the note it came from, so it's cleared.
    func show(_ text: String, selection: NSRange = NSRange()) {
        textView.breakUndoCoalescing()
        textView.string = text
        textView.undoManager?.removeAllActions()
        let length = storage.length
        let start = min(selection.location, length)
        let range = NSRange(location: start, length: min(selection.length, length - start))
        textView.setSelectedRange(range)
        textView.scrollRangeToVisible(range)
        textDidRefresh()
    }

    override func layout() {
        super.layout()
        let width = gutter.preferredWidth
        gutter.frame = NSRect(x: 0, y: 0, width: width, height: bounds.height)
        scrollView.frame = NSRect(x: width, y: 0, width: bounds.width - width, height: bounds.height)
        gutter.needsDisplay = true
    }

    func textDidChange(_ notification: Notification) {
        textDidRefresh()
        onChange?()
    }

    /// Runs before AppKit picks fallback fonts. Any later, and setting the font would undo
    /// them, leaving emoji and other scripts invisible.
    func textStorage(
        _ textStorage: NSTextStorage, willProcessEditing editedMask: NSTextStorageEditActions,
        range editedRange: NSRange, changeInLength delta: Int
    ) {
        guard editedMask.contains(.editedCharacters) else { return }
        layoutManager.typedRange = editedRange
        Highlighter.apply(
            to: textStorage, range: textStorage.mutableString.lineRange(for: editedRange), fontSize: fontSize)
    }

    func textViewDidChangeSelection(_ notification: Notification) { redrawGutter() }

    private func textDidRefresh() {
        gutter.updateLines()
        needsLayout = true
    }

    private func applyFont() {
        let font = Theme.font(size: fontSize)
        let style = NSMutableParagraphStyle()
        style.lineSpacing = round(fontSize * 0.3)
        style.tabStops = []
        style.defaultTabInterval = 4 * (" " as NSString).size(withAttributes: [.font: font]).width
        textView.font = font
        textView.defaultParagraphStyle = style
        textView.typingAttributes = [.font: font, .paragraphStyle: style, .foregroundColor: Theme.text]
        let everything = NSRange(location: 0, length: storage.length)
        storage.addAttribute(.paragraphStyle, value: style, range: everything)
        Highlighter.apply(to: storage, range: everything, fontSize: fontSize)
        gutter.font = font
        needsLayout = true
    }

    @objc private func redrawGutter() { gutter.needsDisplay = true }
}

/// Tells the text view which characters were edited, and not that their whole line was.
/// Coloring a line counts as editing it, and the text view puts the cursor at the end of an edit.
private final class EditLayoutManager: NSLayoutManager {
    /// The characters in the edit being processed, from before their line was colored.
    var typedRange: NSRange?

    override func processEditing(
        for textStorage: NSTextStorage, edited editMask: NSTextStorageEditActions, range newCharRange: NSRange,
        changeInLength delta: Int, invalidatedRange invalidatedCharRange: NSRange
    ) {
        let range = typedRange ?? newCharRange
        typedRange = nil
        super.processEditing(
            for: textStorage, edited: editMask, range: range, changeInLength: delta,
            invalidatedRange: invalidatedCharRange.union(newCharRange))
    }
}

extension NSTextView {
    /// Writing Tools would rewrite notes as prose, so keep it to the basics where it exists.
    fileprivate func limitWritingTools() {
        if #available(macOS 15.0, *) { writingToolsBehavior = .limited }
    }
}
