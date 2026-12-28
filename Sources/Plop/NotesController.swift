import AppKit

/// Ties the window to the notes on disk. Typing is saved within a third of a second.
@MainActor
final class NotesController: NSObject, NSWindowDelegate, NSMenuItemValidation {
    let window: NSWindow
    private let store: NoteStore
    private let editor: EditorView
    private let frameView: FrameView

    private var current: Note
    private var hasUnsavedText = false
    private var saveTimer: Timer?
    private var messageTimer: Timer?
    /// Stays in the title bar until the text is safely on disk.
    private var saveError: (any Error)?

    private enum Key {
        static let lastNote = "lastNote"
        static let selectionStart = "selectionStart"
        static let selectionLength = "selectionLength"
        static let fontSize = "fontSize"
    }
    private static let defaultFontSize: CGFloat = 14
    private let defaults: UserDefaults

    init(store: NoteStore, defaults: UserDefaults = .standard) {
        self.store = store
        self.defaults = defaults
        let size = defaults.double(forKey: Key.fontSize)
        editor = EditorView(fontSize: size > 0 ? size : Self.defaultFontSize)
        frameView = FrameView(editor: editor)

        let last = defaults.string(forKey: Key.lastNote).flatMap(store.note(id:))
        current = last ?? store.notes.first ?? store.makeNote()

        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 680, height: 460),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        super.init()

        configureWindow()
        editor.onChange = { [weak self] in self?.textChanged() }
        frameView.onClickOutsideList = { [weak self] in self?.closeList() }
        for button in [frameView.titleButton, frameView.listButton] {
            button.target = self
            button.action = #selector(toggleList)
        }

        let selection =
            last == nil
            ? NSRange()
            : NSRange(
                location: max(0, defaults.integer(forKey: Key.selectionStart)),
                length: max(0, defaults.integer(forKey: Key.selectionLength)))
        show(current, selection: selection)
    }

    private func configureWindow() {
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.minSize = NSSize(width: 380, height: 240)
        window.contentView = frameView
        window.delegate = self
        window.center()
        window.setFrameAutosaveName("Main")
    }

    func showWindow() {
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(editor.textView)
    }

    /// Scrolls to where the cursor was. Only works once the window has been laid out.
    func scrollToCursor() {
        window.layoutIfNeeded()
        editor.textView.scrollRangeToVisible(editor.textView.selectedRange())
    }

    // MARK: Saving

    private func textChanged() {
        current.text = editor.textView.string
        hasUnsavedText = true
        updateTitle()
        // Not restarted by each keystroke, so typing without a pause is saved too.
        if saveTimer == nil { scheduleSave(after: 0.3) }
    }

    private func scheduleSave(after delay: TimeInterval) {
        saveTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { () -> Void in self?.save() }
        }
    }

    /// Writes unsaved text to disk. If it can't, the text stays in the window and it tries again soon.
    /// - Returns: Whether everything is saved.
    @discardableResult
    func save() -> Bool {
        saveTimer?.invalidate()
        saveTimer = nil
        rememberPlace()
        guard hasUnsavedText else { return true }
        // A note that never had anything in it doesn't need a file.
        if current.isBlank, store.note(id: current.id) == nil {
            markSaved()
            return true
        }
        do {
            try store.save(current)
            markSaved()
            return true
        } catch {
            saveError = error
            updateTitle()
            scheduleSave(after: 3)
            return false
        }
    }

    private func markSaved() {
        hasUnsavedText = false
        if saveError != nil {
            saveError = nil
            updateTitle()
        }
    }

    private func rememberPlace() {
        let selection = editor.textView.selectedRange()
        defaults.set(current.id, forKey: Key.lastNote)
        defaults.set(selection.location, forKey: Key.selectionStart)
        defaults.set(selection.length, forKey: Key.selectionLength)
    }

    /// Picks up notes that were changed, added or removed outside the app.
    func reloadFromDisk() {
        guard save() else { return }
        let wasOnDisk = store.note(id: current.id) != nil
        do {
            try store.reload()
        } catch {
            showMessage("Can't read the notes folder")
            return
        }
        if let onDisk = store.note(id: current.id) {
            if onDisk.text != current.text { show(onDisk, selection: editor.textView.selectedRange()) }
        } else if wasOnDisk {
            show(store.notes.first ?? store.makeNote())
        }
    }

    // MARK: Moving between notes

    private func show(_ note: Note, selection: NSRange = NSRange()) {
        current = note
        hasUnsavedText = false
        messageTimer?.invalidate()
        messageTimer = nil
        frameView.noteColor = note.color
        editor.show(note.text, selection: selection)
        updateTitle()
        rememberPlace()
    }

    /// Leaves the current note, unless its text couldn't be saved.
    private func leaveCurrentNote() -> Bool {
        guard save() else { return false }
        store.discardIfBlank(id: current.id)
        return true
    }

    private func updateTitle() {
        guard messageTimer == nil else { return }
        let title = current.title
        window.title = title
        if let saveError {
            frameView.title = "Not saved: \(saveError.localizedDescription)"
        } else {
            frameView.title = title
        }
    }

    private func showMessage(_ message: String) {
        messageTimer?.invalidate()
        frameView.title = message
        NSAccessibility.post(
            element: window, notification: .announcementRequested,
            userInfo: [.announcement: message, .priority: NSAccessibilityPriorityLevel.high.rawValue])
        messageTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.messageTimer = nil
                self?.updateTitle()
            }
        }
    }

    // MARK: Commands

    @objc func newNote() {
        closeList()
        showWindow()
        // Already on an empty note.
        if current.isBlank, !hasUnsavedText { return }
        guard leaveCurrentNote() else { return }
        show(store.makeNote())
    }

    @objc func toggleList() {
        if frameView.list != nil {
            closeList()
            return
        }
        showWindow()
        guard save() else { return }
        let list = NoteListView(currentID: current.id) { [store] in store.search($0) }
        list.onClose = { [weak self] in self?.closeList() }
        list.onOpen = { [weak self] in self?.open($0) }
        frameView.list = list
        list.focus()
    }

    private func closeList() {
        guard frameView.list != nil else { return }
        frameView.list = nil
        window.makeFirstResponder(editor.textView)
    }

    private func open(_ note: Note) {
        closeList()
        guard note.id != current.id, leaveCurrentNote() else { return }
        show(note)
    }

    @objc func moveToTrash() {
        closeList()
        // Save first, so what lands in the Trash is what was on screen.
        guard save() else { return }
        do {
            if store.note(id: current.id) != nil { try store.trash(id: current.id) }
            show(store.notes.first ?? store.makeNote())
            showMessage("Moved to Trash")
        } catch {
            showMessage("Not moved: \(error.localizedDescription)")
        }
    }

    /// Uses the color in the menu item's `representedObject`.
    @objc func changeColor(_ item: NSMenuItem) {
        guard let color = item.representedObject as? NoteColor else { return }
        // The list would still have the old file name.
        closeList()
        guard save() else { return }
        do {
            current = try store.changeColor(of: current, to: color)
            frameView.noteColor = current.color
            rememberPlace()
        } catch {
            showMessage("Color not changed: \(error.localizedDescription)")
        }
    }

    @objc func showInFinder() {
        save()
        if store.note(id: current.id) != nil {
            NSWorkspace.shared.activateFileViewerSelecting([store.directory.appending(path: current.id)])
        } else {
            NSWorkspace.shared.open(store.directory)
        }
    }

    @objc func biggerText() { setFontSize(editor.fontSize + 1) }
    @objc func smallerText() { setFontSize(editor.fontSize - 1) }
    @objc func defaultTextSize() { setFontSize(Self.defaultFontSize) }

    private func setFontSize(_ size: CGFloat) {
        editor.fontSize = min(32, max(9, size))
        defaults.set(editor.fontSize, forKey: Key.fontSize)
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(moveToTrash):
            return store.note(id: current.id) != nil || !current.isBlank
        case #selector(changeColor(_:)):
            item.state = item.representedObject as? NoteColor == current.color ? .on : .off
            return true
        default:
            return true
        }
    }

    // MARK: Window

    func windowDidResignKey(_ notification: Notification) { save() }

    /// Saves before the app quits, and asks what to do if that fails.
    /// - Returns: Whether to go ahead and quit.
    func prepareToQuit() -> Bool {
        save()
        if let saveError {
            let alert = NSAlert()
            alert.alertStyle = .critical
            alert.messageText = "This note isn't saved"
            alert.informativeText = "\(saveError.localizedDescription)\n\nCopy the text somewhere else before you quit."
            alert.addButton(withTitle: "Keep Open")
            alert.addButton(withTitle: "Quit Without Saving")
            return alert.runModal() == .alertSecondButtonReturn
        }
        store.discardIfBlank(id: current.id)
        return true
    }
}
