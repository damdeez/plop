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
    /// Waits for a pause in the typing, then for the checkmark to have been seen.
    private var savedMarkTimer: Timer?
    /// Stays in the title bar until the text is safely on disk.
    private var saveError: (any Error)?

    private enum Key {
        static let lastNote = "lastNote"
        static let selectionStart = "selectionStart"
        static let selectionLength = "selectionLength"
        static let fontSize = "fontSize"
        static let staysOnTop = "staysOnTop"
        static let theme = "theme"
    }
    private static let defaultFontSize: CGFloat = 14
    private let defaults: UserDefaults
    private var isCheckingForUpdates = false
    let dictation = Dictation()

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
        frameView.onClickOutsidePanel = { [weak self] in self?.closePanel() }
        for button in [frameView.titleButton, frameView.listButton] {
            button.target = self
            button.action = #selector(toggleList)
        }
        dictation.onChange = { [weak self] in self?.frameView.isListening = $0 }
        frameView.dictationButton.target = self
        frameView.dictationButton.action = #selector(toggleDictation)
        frameView.settingsButton.target = self
        frameView.settingsButton.action = #selector(toggleSettings)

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
        window.minSize = NSSize(width: 380, height: 312)
        window.contentView = frameView
        window.delegate = self
        window.level = defaults.bool(forKey: Key.staysOnTop) ? .floating : .normal
        showTheme()
        window.center()
        window.setFrameAutosaveName("Main")
        // The remembered size can be from a version that allowed a smaller window.
        if window.frame.height < window.minSize.height {
            window.setContentSize(NSSize(width: window.frame.width, height: window.minSize.height))
        }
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
        showSavedMarkAfterPause()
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
            let saved = try store.save(current)
            markSaved()
            if saved.id != current.id {
                current = saved
                rememberPlace()
                showMessage("Changed in another app. Kept both.")
            }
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
            // The pause may have passed while it couldn't be saved.
            if savedMarkTimer == nil { showSavedMark() }
        }
    }

    /// Showing it for every save would make it flicker while typing.
    private func showSavedMarkAfterPause() {
        hideSavedMark()
        savedMarkTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { () -> Void in self?.showSavedMark() }
        }
    }

    private func showSavedMark() {
        hideSavedMark()
        // Only for text that's in a file, and not beside a message about something else.
        guard !hasUnsavedText, messageTimer == nil, store.note(id: current.id) != nil else { return }
        frameView.savedMark.isShown = true
        savedMarkTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { () -> Void in self?.hideSavedMark() }
        }
    }

    private func hideSavedMark() {
        savedMarkTimer?.invalidate()
        savedMarkTimer = nil
        frameView.savedMark.isShown = false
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
        (frameView.panel as? NoteListView)?.reload()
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
        hideSavedMark()
        frameView.noteColor = note.color
        editor.show(note.text, selection: selection)
        updateTitle()
        rememberPlace()
        refreshSettings()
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
        hideSavedMark()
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
        closePanel()
        showWindow()
        // Already on an empty note.
        if current.isBlank, !hasUnsavedText { return }
        guard leaveCurrentNote() else { return }
        show(store.makeNote())
    }

    @objc func toggleList() {
        if frameView.panel is NoteListView {
            closePanel()
            return
        }
        showWindow()
        guard save() else { return }
        let list = NoteListView(currentID: current.id) { [store] in store.search($0) }
        list.onOpen = { [weak self] in self?.open($0) }
        openPanel(list)
    }

    @objc func toggleSettings() {
        if frameView.panel is SettingsView {
            closePanel()
            return
        }
        showWindow()
        let settings = SettingsView(values: settingsValues)
        settings.onOpensAtLogin = { [weak self] in self?.setOpensAtLogin($0) }
        settings.onStaysOnTop = { [weak self] in self?.setStaysOnTop($0) }
        settings.onTheme = { [weak self] in self?.setTheme($0) }
        settings.onFontSize = { [weak self] in self?.setFontSize($0) }
        settings.onNoteColor = { [weak self] in self?.changeColor(to: $0) }
        settings.onShowInFinder = { [weak self] in self?.showInFinder() }
        settings.onCheckForUpdates = { [weak self] in self?.checkForUpdates() }
        openPanel(settings)
    }

    private func openPanel(_ panel: PanelView) {
        panel.onClose = { [weak self] in self?.closePanel() }
        frameView.panel = panel
        window.recalculateKeyViewLoop()
        panel.focus()
    }

    private func closePanel() {
        guard frameView.panel != nil else { return }
        frameView.panel = nil
        window.makeFirstResponder(editor.textView)
    }

    private func open(_ note: Note) {
        closePanel()
        guard note.id != current.id else { return }
        // The file may have changed since the list was made.
        guard let latest = store.refresh(id: note.id) else {
            showMessage("That note isn't there anymore")
            return
        }
        guard leaveCurrentNote() else { return }
        show(latest)
    }

    @objc func moveToTrash() {
        closePanel()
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

    func changeColor(to color: NoteColor) {
        // The list would still have the old file name.
        if frameView.panel is NoteListView { closePanel() }
        guard save() else { return }
        do {
            current = try store.changeColor(of: current, to: color)
            frameView.noteColor = current.color
            rememberPlace()
            refreshSettings()
        } catch {
            showMessage("Color not changed: \(error.localizedDescription)")
        }
    }

    /// The words go to whatever has the keyboard, so that has to be the note.
    @objc func toggleDictation() {
        closePanel()
        showWindow()
        dictation.toggle()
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
        editor.fontSize = min(EditorView.fontSizes.upperBound, max(EditorView.fontSizes.lowerBound, size))
        defaults.set(editor.fontSize, forKey: Key.fontSize)
        refreshSettings()
    }

    @objc func toggleStaysOnTop() { setStaysOnTop(window.level == .normal) }

    private func setStaysOnTop(_ staysOnTop: Bool) {
        window.level = staysOnTop ? .floating : .normal
        defaults.set(staysOnTop, forKey: Key.staysOnTop)
        refreshSettings()
    }

    private var theme: ThemeChoice { defaults.string(forKey: Key.theme).flatMap(ThemeChoice.init) ?? .auto }

    private func setTheme(_ theme: ThemeChoice) {
        defaults.set(theme.rawValue, forKey: Key.theme)
        showTheme()
        refreshSettings()
    }

    private func showTheme() {
        window.appearance = theme.appearance
        frameView.isMidnight = theme == .midnight
    }

    @objc func checkForUpdates() {
        guard !isCheckingForUpdates else { return }
        isCheckingForUpdates = true
        refreshSettings()
        Task {
            let result: Result<Updates.Result, any Error>
            do { result = .success(try await Updates.check()) } catch { result = .failure(error) }
            isCheckingForUpdates = false
            refreshSettings()
            await showUpdate(result)
        }
    }

    private func showUpdate(_ result: Result<Updates.Result, any Error>) async {
        let alert = NSAlert()
        switch result {
        case .success(.upToDate):
            alert.messageText = "Plop is up to date"
            alert.informativeText = "You have version \(Updates.currentVersion)."
        case .success(.available(let version)):
            alert.messageText = "Plop \(version) is available"
            alert.informativeText = "You have version \(Updates.currentVersion)."
            alert.addButton(withTitle: "Open Download Page")
            alert.addButton(withTitle: "Not Now")
        case .failure(let error):
            alert.messageText = "Plop couldn't check for updates"
            alert.informativeText = error.localizedDescription
        }
        window.makeKeyAndOrderFront(nil)
        let response = await alert.beginSheetModal(for: window)
        if case .success(.available) = result, response == .alertFirstButtonReturn {
            NSWorkspace.shared.open(Updates.page)
        }
    }

    private func setOpensAtLogin(_ opensAtLogin: Bool) {
        do {
            try LoginItem.setEnabled(opensAtLogin)
        } catch {
            let alert = NSAlert()
            alert.messageText = "Plop couldn't change Open at login"
            alert.informativeText =
                "\(error.localizedDescription)\n\nYou can change it in System Settings > General > Login Items."
            alert.runModal()
        }
        // Shows what macOS ended up with, which may not be what was asked for.
        refreshSettings()
    }

    private var settingsValues: SettingsView.Values {
        .init(
            opensAtLogin: LoginItem.isEnabled, staysOnTop: window.level == .floating,
            theme: theme, fontSize: editor.fontSize, noteColor: current.color,
            isCheckingForUpdates: isCheckingForUpdates)
    }

    /// The values can change from the menus, in System Settings or with the note while the panel is open.
    func refreshSettings() { (frameView.panel as? SettingsView)?.values = settingsValues }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(moveToTrash):
            return store.note(id: current.id) != nil || !current.isBlank
        case #selector(toggleStaysOnTop):
            item.state = window.level == .floating ? .on : .off
            return true
        case #selector(checkForUpdates):
            return !isCheckingForUpdates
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
