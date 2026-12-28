import AppKit

/// The list that drops down from the title bar: type to search, arrows to move, Return to open.
final class NoteListView: NSView, NSTableViewDataSource, NSTableViewDelegate, NSTextFieldDelegate {
    var onOpen: ((Note) -> Void)?
    var onClose: (() -> Void)?

    private let search: (String) -> [Note]
    private let currentID: String
    private var notes: [Note] = []

    private let field = NSTextField()
    private let table = NSTableView()
    private let scrollView = NSScrollView()
    private let emptyLabel = NSTextField(labelWithString: "")

    private static let rowHeight: CGFloat = 32
    private static let fieldHeight: CGFloat = 44

    init(currentID: String, search: @escaping (String) -> [Note]) {
        self.currentID = currentID
        self.search = search
        super.init(frame: .zero)
        wantsLayer = true
        shadow = NSShadow()
        layer?.cornerRadius = 10
        layer?.borderWidth = 1
        layer?.shadowOpacity = 0.35
        layer?.shadowRadius = 18
        layer?.shadowOffset = CGSize(width: 0, height: -8)

        field.placeholderString = "Find a note"
        field.font = Theme.font(size: 14)
        field.textColor = Theme.text
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.setAccessibilityLabel("Find a note")
        field.delegate = self

        table.addTableColumn(NSTableColumn(identifier: .init("note")))
        table.headerView = nil
        table.style = .plain
        table.rowHeight = Self.rowHeight
        table.intercellSpacing = .zero
        table.backgroundColor = .clear
        table.selectionHighlightStyle = .none
        table.allowsEmptySelection = true
        table.refusesFirstResponder = true
        table.setAccessibilityLabel("Notes")
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(openClicked)

        scrollView.documentView = table
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.wantsLayer = true
        scrollView.layer?.cornerRadius = 9
        scrollView.layer?.masksToBounds = true

        emptyLabel.font = Theme.font(size: 13)
        emptyLabel.textColor = Theme.dimText
        emptyLabel.alignment = .center

        addSubview(field)
        addSubview(scrollView)
        addSubview(emptyLabel)
        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    override var isFlipped: Bool { true }
    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.backgroundColor = Theme.panel.cgColor
        layer?.borderColor = Theme.panelEdge.cgColor
    }

    /// Tall enough for the notes, up to nine of them.
    var preferredHeight: CGFloat {
        Self.fieldHeight + Self.rowHeight * CGFloat(min(9, max(1, notes.count))) + 8
    }

    override func layout() {
        super.layout()
        field.frame = NSRect(x: 14, y: 13, width: bounds.width - 28, height: 20)
        let list = NSRect(
            x: 1, y: Self.fieldHeight, width: bounds.width - 2, height: bounds.height - Self.fieldHeight - 8)
        scrollView.frame = list
        table.tableColumns[0].width = list.width
        emptyLabel.frame = NSRect(x: 14, y: list.minY + 7, width: list.width - 28, height: 18)
    }

    func focus() { window?.makeFirstResponder(field) }

    private func refresh() {
        notes = search(field.stringValue)
        table.reloadData()
        let searching = !field.stringValue.isEmpty
        let row = searching ? 0 : notes.firstIndex { $0.id == currentID } ?? 0
        select(row)
        emptyLabel.stringValue = searching ? "No notes match" : "No notes yet"
        emptyLabel.isHidden = !notes.isEmpty
        superview?.needsLayout = true
    }

    private func select(_ row: Int) {
        guard notes.indices.contains(row) else { return }
        table.selectRowIndexes([row], byExtendingSelection: false)
        table.scrollRowToVisible(row)
    }

    private func open(_ row: Int) {
        guard notes.indices.contains(row) else { return }
        onOpen?(notes[row])
    }

    @objc private func openClicked() { open(table.clickedRow) }

    // MARK: Search field

    func controlTextDidChange(_ notification: Notification) { refresh() }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(moveDown(_:)): select(min(table.selectedRow + 1, notes.count - 1))
        case #selector(moveUp(_:)): select(max(table.selectedRow - 1, 0))
        case #selector(insertNewline(_:)): open(table.selectedRow)
        case #selector(cancelOperation(_:)): onClose?()
        case #selector(insertTab(_:)), #selector(insertBacktab(_:)): break
        default: return false
        }
        return true
    }

    // MARK: Table

    func numberOfRows(in tableView: NSTableView) -> Int { notes.count }

    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        let note = notes[row]
        return NoteRow(note: note) { [weak self] in self?.onOpen?(note) }
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        table.enumerateAvailableRowViews { rowView, row in
            (rowView.view(atColumn: 0) as? NoteRow)?.isSelected = self.table.selectedRow == row
        }
    }

    func tableView(_ tableView: NSTableView, didAdd rowView: NSTableRowView, forRow row: Int) {
        (rowView.view(atColumn: 0) as? NoteRow)?.isSelected = tableView.selectedRow == row
    }
}

/// A strip of the note's color with its line count, then its title and when it was last edited.
/// The selected row is filled with the color.
private final class NoteRow: NSTableCellView {
    var isSelected = false { didSet { needsDisplay = true } }
    private let note: Note
    private let lines: String
    private let edited: String
    private let onPress: () -> Void

    init(note: Note, onPress: @escaping () -> Void) {
        self.note = note
        self.onPress = onPress
        lines = note.lineCount > 999 ? "999+" : String(note.lineCount)
        edited =
            -note.modified.timeIntervalSinceNow < 60
            ? "just now" : note.modified.formatted(.relative(presentation: .named, unitsStyle: .abbreviated))
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("\(note.title), \(lines) lines, edited \(edited)")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    override var isFlipped: Bool { true }

    /// How VoiceOver opens a note. Clicks go through the table instead.
    override func accessibilityPerformPress() -> Bool {
        onPress()
        return true
    }

    override func draw(_ dirtyRect: NSRect) {
        let stripWidth: CGFloat = 44
        note.color.nsColor.setFill()
        (isSelected ? bounds : NSRect(x: 0, y: 0, width: stripWidth, height: bounds.height)).fill()

        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        /// Draws from `x`, or up to `x` when there's no width. Returns how wide the text is.
        @discardableResult
        func draw(
            _ text: String, size: CGFloat, weight: NSFont.Weight = .regular, color: NSColor, x: CGFloat,
            width: CGFloat? = nil
        ) -> CGFloat {
            let string = NSAttributedString(
                string: text,
                attributes: [
                    .font: Theme.font(size: size, weight: weight), .foregroundColor: color, .paragraphStyle: style,
                ])
            let measured = string.size()
            let rect = NSRect(
                x: width == nil ? x - measured.width : x, y: ((bounds.height - measured.height) / 2).rounded(),
                width: width ?? ceil(measured.width) + 1, height: measured.height)
            string.draw(in: rect)
            return measured.width
        }

        draw(lines, size: 12, color: isSelected ? Theme.onNoteColor : Theme.onNoteColorQuiet, x: stripWidth - 9)
        let dateWidth = draw(
            edited, size: 11, color: isSelected ? Theme.onNoteColor : Theme.dimText, x: bounds.maxX - 14)
        draw(
            note.title, size: 13, weight: isSelected ? .semibold : .regular,
            color: isSelected ? Theme.onNoteColor : Theme.text,
            x: stripWidth + 12, width: max(0, bounds.width - stripWidth - 12 - dateWidth - 28))
    }
}
