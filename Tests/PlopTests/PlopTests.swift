import AppKit
import Foundation
import Testing

@testable import Plop

@MainActor
struct NoteStoreTests {
    let directory = FileManager.default.temporaryDirectory.appending(path: "PlopTests-\(UUID().uuidString)")

    @Test func notesSurviveReopeningTheStore() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let text = "# Groceries\n- eggs 🥚\n\tindented \"quote\"\n"
        let store = try NoteStore(directory: directory)
        var note = store.makeNote()
        note.text = text
        try store.save(note)

        let reopened = try NoteStore(directory: directory)
        #expect(reopened.notes.count == 1)
        #expect(reopened.notes.first?.text == text)
        #expect(reopened.notes.first?.title == "Groceries")
        #expect(reopened.notes.first?.color == note.color)
    }

    @Test func lastEditedNoteComesFirst() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try NoteStore(directory: directory)
        var first = store.makeNote()
        first.text = "first"
        try store.save(first)
        var second = store.makeNote()
        second.text = "second"
        try store.save(second)
        #expect(first.id != second.id)
        #expect(store.notes.map(\.text) == ["second", "first"])
        try store.save(first)
        #expect(store.notes.map(\.text) == ["first", "second"])
    }

    @Test func newNotesUseEveryColorBeforeRepeating() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try NoteStore(directory: directory)
        for _ in NoteColor.automatic {
            var note = store.makeNote()
            note.text = "x"
            try store.save(note)
        }
        #expect(Set(store.notes.map(\.color)) == Set(NoteColor.automatic))
    }

    @Test func changingTheColorRenamesTheFileAndNothingElse() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try NoteStore(directory: directory)
        for (id, text) in [("a-teal.txt", "one"), ("a-rust.txt", "two"), ("my.old note.txt", "three")] {
            try Data(text.utf8).write(to: directory.appending(path: id))
        }
        try store.reload()

        // The name it wants is taken, so it gets a number instead of replacing that note.
        let renamed = try store.changeColor(of: try #require(store.note(id: "a-teal.txt")), to: .rust)
        #expect(renamed.id == "a-2-rust.txt")
        let other = try store.changeColor(of: try #require(store.note(id: "my.old note.txt")), to: .pine)
        #expect(other.id == "my.old note-pine.txt" || other.id == "my.old note.txt")
        #expect(other.color == .pine)

        let reopened = try NoteStore(directory: directory)
        #expect(reopened.note(id: "a-2-rust.txt")?.text == "one")
        #expect(reopened.note(id: "a-rust.txt")?.text == "two")
        #expect(Set(reopened.notes.map(\.text)) == ["one", "two", "three"])
        #expect(Set(reopened.notes.map(\.id)) == Set(store.notes.map(\.id)))
    }

    @Test func onlyBlankNotesAreDiscarded() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try NoteStore(directory: directory)
        var note = store.makeNote()
        note.text = "keep"
        try store.save(note)
        store.discardIfBlank(id: note.id)
        #expect(store.notes.count == 1)
        note.text = " \n"
        try store.save(note)
        store.discardIfBlank(id: note.id)
        #expect(try NoteStore(directory: directory).notes.isEmpty)
    }

    @Test func unreadableFilesAreLeftAlone() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appending(path: "binary.txt")
        try Data([0xFF, 0xFE, 0x00, 0xD8]).write(to: file)
        #expect(try NoteStore(directory: directory).notes.isEmpty)
        #expect(FileManager.default.fileExists(atPath: file.path))
    }

    @Test func savingNeverReplacesAFileItHasNotRead() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try NoteStore(directory: directory)
        var note = store.makeNote()
        note.text = "mine"
        // Not text, so it isn't listed either. That's no reason to write over it.
        let binary = Data([0xFF, 0xFE, 0x00, 0xD8])
        try binary.write(to: directory.appending(path: note.id))
        let saved = try store.save(note)
        #expect(saved.id != note.id)
        #expect(saved.color == note.color)
        #expect(try Data(contentsOf: directory.appending(path: note.id)) == binary)
        #expect(store.notes == [saved])
    }

    /// These come back from disk with different bytes or none, which mustn't look like a change by another app.
    @Test(arguments: ["\u{FEFF}starts with a mark", "cafe\u{301} café", "a\r\nb\rc\u{2028}d", "nul \0 inside", ""])
    func savingAgainKeepsTheSameFile(text: String) throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: directory.appending(path: "a-teal.txt"))
        let store = try NoteStore(directory: directory)
        var note = try #require(store.note(id: "a-teal.txt"))
        for more in ["x", "y"] {
            note.text += more
            note = try store.save(note)
        }
        // Deleting it elsewhere isn't a change to keep, so the text goes back where it was.
        try FileManager.default.removeItem(at: directory.appending(path: "a-teal.txt"))
        note = try store.save(note)
        #expect(note.id == "a-teal.txt")
        #expect(try NoteStore(directory: directory).notes.map(\.id) == ["a-teal.txt"])
    }

    @Test func searchMatchesAllWordsInAnyOrder() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try NoteStore(directory: directory)
        var note = store.makeNote()
        note.text = "Call the café\nabout Friday"
        try store.save(note)
        #expect(store.search("friday cafe").count == 1)
        #expect(store.search("friday tea").isEmpty)
        #expect(store.search("").count == 1)
    }
}

@MainActor
struct WindowTests {
    @Test func otherScriptsAndEmojiGetAFontThatHasThem() throws {
        _ = NSApplication.shared
        let editor = EditorView(fontSize: 14)
        func font(at character: String) throws -> String {
            let storage = try #require(editor.textView.textStorage)
            let index = (storage.string as NSString).range(of: character).location
            storage.ensureAttributesAreFixed(in: NSRange(location: 0, length: storage.length))
            return try #require(storage.attribute(.font, at: index, effectiveRange: nil) as? NSFont).fontName
        }
        let plain = Theme.font(size: 14).fontName
        editor.show("# abc 日本 🥚\nplain 語")
        for _ in 1...2 {
            #expect(try font(at: "🥚") != plain)
            #expect(try font(at: "語") != plain)
            #expect(try font(at: "p") == plain)
            // Again after an edit on the line and a new text size.
            editor.textView.insertText("x", replacementRange: NSRange(location: 3, length: 0))
            editor.fontSize = 14
        }
    }

    /// Coloring the line again after an edit mustn't take the cursor to the end of it.
    @Test(arguments: ["one two three", "- one two three", "# one two three\nnext"])
    func theCursorStaysWhereTheEditWas(text: String) throws {
        _ = NSApplication.shared
        let editor = EditorView(fontSize: 14)
        let textView = editor.textView
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: .titled, backing: .buffered,
            defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = editor
        window.makeFirstResponder(textView)
        let middle = (text as NSString).range(of: "two").location
        let here = NSRange(location: NSNotFound, length: 0)
        func cursor(after edit: () -> Void) -> NSRange {
            editor.show(text, selection: NSRange(location: middle, length: 0))
            edit()
            return textView.selectedRange()
        }

        #expect(cursor { textView.insertText("t", replacementRange: here) } == NSRange(location: middle + 1, length: 0))
        #expect(textView.string == (text as NSString).replacingOccurrences(of: "two", with: "ttwo"))
        #expect(cursor { textView.deleteBackward(nil) } == NSRange(location: middle - 1, length: 0))
        #expect(cursor { textView.deleteForward(nil) } == NSRange(location: middle, length: 0))
        #expect(cursor { textView.insertTab(nil) } == NSRange(location: middle + 1, length: 0))
        #expect(cursor { textView.deleteWordForward(nil) } == NSRange(location: middle, length: 0))
        #expect(cursor { textView.insertNewline(nil) }.length == 0)
        #expect((textView.string as NSString).substring(from: textView.selectedRange().location).hasPrefix("two"))
        // An accent or another script on its way in, before it's settled.
        let marked = cursor {
            textView.setMarkedText("´", selectedRange: NSRange(location: 1, length: 0), replacementRange: here)
        }
        #expect(marked == NSRange(location: middle + 1, length: 0))
        #expect(textView.markedRange() == NSRange(location: middle, length: 1))
        textView.insertText("é", replacementRange: here)
        #expect(textView.selectedRange() == NSRange(location: middle + 1, length: 0))
        #expect(textView.string == (text as NSString).replacingOccurrences(of: "two", with: "étwo"))
    }

    /// The buttons sit under the transparent title bar, which must let clicks through.
    @Test func titleBarButtonsGetClicks() throws {
        _ = NSApplication.shared
        let editor = EditorView(fontSize: 14)
        let frame = FrameView(editor: editor)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 680, height: 460),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.contentView = frame
        frame.title = "A note"
        window.layoutIfNeeded()
        let root = try #require(frame.superview)
        for button in [frame.titleButton, frame.listButton, frame.dictationButton, frame.settingsButton] {
            let point = root.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), from: button)
            #expect(root.hitTest(root.superview?.convert(point, from: root) ?? point) === button)
        }
    }
}

/// One at a time, because they share a settings file. A new one each time would pile up.
@MainActor
@Suite(.serialized)
final class ControllerTests {
    let directory = FileManager.default.temporaryDirectory.appending(path: "PlopTests-\(UUID().uuidString)")
    let suite = "me.damdeez.Plop.tests"
    let defaults: UserDefaults

    init() throws {
        _ = NSApplication.shared
        defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
    }

    deinit {
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.path)
        try? FileManager.default.removeItem(at: directory)
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    /// What a restart does: everything is read from disk again.
    private func launch() throws -> (controller: NotesController, frame: FrameView) {
        let controller = NotesController(store: try NoteStore(directory: directory), defaults: defaults)
        return (controller, try #require(controller.window.contentView as? FrameView))
    }

    private func type(_ text: String, in frame: FrameView) {
        frame.editor.textView.insertText(text, replacementRange: frame.editor.textView.selectedRange())
    }

    /// Not `performClick`, which stops the main run loop. The test process then ends early, with exit code 0.
    private func press(_ control: NSControl) { control.sendAction(control.action, to: control.target) }

    @Test func aRestartBringsBackTheNoteAndCursor() throws {
        let first = try launch()
        type("one\ntwo", in: first.frame)
        #expect(first.controller.save())
        first.controller.newNote()
        type("another", in: first.frame)
        first.frame.editor.textView.setSelectedRange(NSRange(location: 3, length: 2))
        #expect(first.controller.prepareToQuit())

        let second = try launch()
        #expect(second.frame.editor.textView.string == "another")
        #expect(second.frame.editor.textView.selectedRange() == NSRange(location: 3, length: 2))
        #expect(try NoteStore(directory: directory).notes.count == 2)
    }

    @Test func aFailedSaveKeepsTheTextAndSaysSo() throws {
        let (controller, frame) = try launch()
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directory.path)
        type("precious", in: frame)
        #expect(!controller.save())
        #expect(frame.title.hasPrefix("Not saved"))
        controller.newNote()
        #expect(frame.editor.textView.string == "precious")

        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.path)
        #expect(controller.save())
        #expect(frame.title == "precious")
        #expect(try NoteStore(directory: directory).notes.map(\.text) == ["precious"])
    }

    /// Waits for the timers in the controller, which run while the test sleeps.
    private func savedMark(in frame: FrameView, becomes isShown: Bool) async throws -> Bool {
        let deadline = ContinuousClock.now + .seconds(10)
        while frame.savedMark.isShown != isShown, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        return frame.savedMark.isShown == isShown
    }

    @Test func aPauseShowsThatTheNoteIsSaved() async throws {
        let (controller, frame) = try launch()
        type("one", in: frame)
        #expect(controller.save())
        #expect(!frame.savedMark.isShown, "Shows while typing")
        #expect(try await savedMark(in: frame, becomes: true))
        #expect(try NoteStore(directory: directory).notes.map(\.text) == ["one"])
        #expect(try await savedMark(in: frame, becomes: false), "Stays forever")

        type(" two", in: frame)
        #expect(try await savedMark(in: frame, becomes: true))
        type(" three", in: frame)
        #expect(!frame.savedMark.isShown, "Stays while typing")
        #expect(try await savedMark(in: frame, becomes: true))
        controller.newNote()
        #expect(!frame.savedMark.isShown, "Shows on another note")
    }

    @Test func theSavedMarkWaitsForAFailedSave() async throws {
        let (controller, frame) = try launch()
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directory.path)
        type("precious", in: frame)
        try await Task.sleep(for: .seconds(1.5))
        #expect(frame.title.hasPrefix("Not saved"))
        #expect(!frame.savedMark.isShown)

        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.path)
        #expect(controller.save())
        #expect(frame.savedMark.isShown)
    }

    @Test func changingTheColorKeepsTextCursorAndUndo() throws {
        let (controller, frame) = try launch()
        // Once before the note has a file, and once with text that hasn't been saved yet.
        for color in [NoteColor.violet, .pine] {
            controller.changeColor(to: color)
            #expect(frame.noteColor == color)
            if color == .violet { type("typed just now", in: frame) }
        }
        frame.editor.textView.setSelectedRange(NSRange(location: 5, length: 4))
        controller.changeColor(to: .teal)
        #expect(frame.editor.textView.selectedRange() == NSRange(location: 5, length: 4))
        #expect(frame.editor.textView.undoManager?.canUndo == true)
        #expect(controller.prepareToQuit())

        let second = try launch()
        #expect(second.frame.noteColor == .teal)
        #expect(second.frame.editor.textView.string == "typed just now")
        #expect(second.frame.editor.textView.selectedRange() == NSRange(location: 5, length: 4))
        #expect(try NoteStore(directory: directory).notes.count == 1)
    }

    @Test func settingsShowAndChangeWhatTheNoteUses() throws {
        let (controller, frame) = try launch()
        controller.toggleSettings()
        let settings = try #require(frame.panel as? SettingsView)
        func chosen() -> [NoteColor] { settings.swatches.filter(\.isChosen).map(\.noteColor) }
        #expect(chosen() == [frame.noteColor])

        for swatch in settings.swatches {
            press(swatch)
            #expect(frame.noteColor == swatch.noteColor)
            #expect(chosen() == [swatch.noteColor])
        }

        settings.fontSizeStepper.doubleValue = 20
        press(settings.fontSizeStepper)
        #expect(frame.editor.fontSize == 20)
        // The menu's shortcuts still work, and the panel keeps up.
        controller.smallerText()
        #expect(settings.values.fontSize == 19)
        #expect(settings.fontSizeStepper.doubleValue == 19)
        #expect(try launch().frame.editor.fontSize == 19)
    }

    @Test func keepOnTopIsRemembered() throws {
        let (controller, frame) = try launch()
        #expect(controller.window.level == .normal)
        controller.toggleSettings()
        let settings = try #require(frame.panel as? SettingsView)
        settings.onTopSwitch.state = .on
        press(settings.onTopSwitch)
        #expect(controller.window.level == .floating)

        let second = try launch()
        #expect(second.controller.window.level == .floating)
        second.controller.toggleStaysOnTop()
        #expect(second.controller.window.level == .normal)
        #expect(try launch().controller.window.level == .normal)
    }

    @Test func checkingABoxIsSavedAndCanBeUndone() throws {
        let (controller, frame) = try launch()
        let textView = frame.editor.textView
        let original = "- [ ] eggs\n- [x] milk\nplain\n1. [ ] tea"
        // Not typed, because undo groups everything that happens in one event.
        frame.editor.show(original)
        textView.setSelectedRange(NSRange(location: 8, length: 0))
        textView.toggleCheckboxes(nil)
        #expect(textView.string.hasPrefix("- [x] eggs\n"))
        #expect(textView.selectedRange() == NSRange(location: 8, length: 0))
        #expect(controller.save())
        #expect(try NoteStore(directory: directory).notes.first?.text == textView.string)
        textView.undoManager?.undo()
        #expect(textView.string == original)

        // A mix gets checked first, then all of it unchecked.
        textView.selectAll(nil)
        textView.toggleCheckboxes(nil)
        #expect(textView.string == "- [x] eggs\n- [x] milk\nplain\n1. [x] tea")
        textView.toggleCheckboxes(nil)
        #expect(textView.string == "- [ ] eggs\n- [ ] milk\nplain\n1. [ ] tea")
    }

    @Test func returnContinuesAndEndsLists() throws {
        let (_, frame) = try launch()
        let textView = frame.editor.textView
        func pressReturn(after text: String) -> String {
            frame.editor.show(text, selection: NSRange(location: (text as NSString).length, length: 0))
            textView.insertNewline(nil)
            return textView.string
        }
        #expect(pressReturn(after: "- eggs") == "- eggs\n- ")
        #expect(pressReturn(after: "  * eggs 🥚") == "  * eggs 🥚\n  * ")
        #expect(pressReturn(after: "- [x] eggs") == "- [x] eggs\n- [ ] ")
        #expect(pressReturn(after: "9. eggs") == "9. eggs\n10. ")
        #expect(pressReturn(after: "- eggs\n- ") == "- eggs\n")
        #expect(pressReturn(after: "- [ ] ") == "")
        #expect(pressReturn(after: "\tcode") == "\tcode\n\t")
        #expect(pressReturn(after: "-5 degrees") == "-5 degrees\n")
        #expect(pressReturn(after: "3.5 km") == "3.5 km\n")

        // Before the marker, it only makes room above.
        frame.editor.show("- eggs")
        textView.insertNewline(nil)
        #expect(textView.string == "\n- eggs")
    }

    @Test func clicksFindCheckboxesAndLinks() throws {
        let (controller, frame) = try launch()
        controller.window.layoutIfNeeded()
        let textView = frame.editor.textView
        let text = "🥚\n- [ ] eggs from https://example.com/a."
        frame.editor.show(text)
        let layout = try #require(textView.layoutManager)
        func center(of character: Int) throws -> NSPoint {
            let glyph = layout.glyphIndexForCharacter(at: character)
            let rect = layout.boundingRect(
                forGlyphRange: NSRange(location: glyph, length: 1), in: try #require(textView.textContainer))
            return NSPoint(x: rect.midX + textView.textContainerOrigin.x, y: rect.midY + textView.textContainerOrigin.y)
        }
        let box = (text as NSString).range(of: "[ ]").location
        for character in box...box + 2 { #expect(textView.box(at: try center(of: character))?.position == box + 1) }
        #expect(textView.box(at: try center(of: box + 5)) == nil)
        #expect(textView.box(at: try center(of: box - 2)) == nil)
        let link = (text as NSString).range(of: "example").location
        #expect(textView.link(at: try center(of: link))?.absoluteString == "https://example.com/a")
        #expect(textView.link(at: try center(of: box + 5)) == nil)

        var opened: [URL] = []
        textView.openLink = { opened.append($0) }
        func click(_ point: NSPoint, _ modifiers: NSEvent.ModifierFlags = []) throws {
            let event = NSEvent.mouseEvent(
                with: .leftMouseDown, location: textView.convert(point, to: nil), modifierFlags: modifiers,
                timestamp: 0, windowNumber: controller.window.windowNumber, context: nil, eventNumber: 0,
                clickCount: 1, pressure: 1)
            textView.mouseDown(with: try #require(event))
        }
        try click(try center(of: link), .command)
        #expect(opened.map(\.absoluteString) == ["https://example.com/a"])
        #expect(textView.string == text)
        try click(try center(of: box))
        #expect(textView.string == text.replacing("[ ]", with: "[x]"))
        try click(try center(of: box))
        #expect(textView.string == text)
        #expect(opened.count == 1)

        // The empty space after the end of a line isn't part of it.
        var beyond = try center(of: (text as NSString).length - 2)
        beyond.x += 200
        #expect(textView.link(at: beyond) == nil)
    }

    @Test func onlyOnePanelIsOpenAndItHoldsTheKeyboard() throws {
        let (controller, frame) = try launch()
        type("text", in: frame)
        controller.toggleSettings()
        #expect(controller.window.firstResponder === frame.panel)
        controller.toggleList()
        #expect(frame.panel is NoteListView)
        #expect(frame.subviews.filter { $0 is PanelView }.count == 1)
        controller.toggleSettings()
        #expect(frame.panel is SettingsView)
        frame.panel?.cancelOperation(nil)
        #expect(frame.panel == nil)
        #expect(controller.window.firstResponder === frame.editor.textView)
        #expect(frame.editor.textView.string == "text")
    }

    @Test func theDictationButtonFollowsMacOS() throws {
        let (controller, frame) = try launch()
        #expect(Dictation.isAvailable)
        #expect(!frame.dictationButton.isHidden)
        var presses = 0
        controller.dictation.toggle = {
            #expect(controller.window.firstResponder === frame.editor.textView)
            presses += 1
        }
        controller.toggleSettings()
        press(frame.dictationButton)
        #expect(presses == 1)
        #expect(frame.panel == nil)

        NotificationCenter.default.post(name: Dictation.didStart, object: nil)
        #expect(frame.dictationButton.toolTip == "Stop dictation")
        #expect(frame.dictationButton.image?.accessibilityDescription == "Stop dictation")
        press(frame.dictationButton)
        #expect(presses == 2)
        NotificationCenter.default.post(name: Dictation.didEnd, object: nil)
        #expect(frame.dictationButton.toolTip == "Start dictation")
    }

    /// Without the check first, macOS starts dictation again instead of stopping it.
    @Test func dictationChecksTheMenuItemBeforeChoosingIt() throws {
        final class Target: NSObject, NSMenuItemValidation {
            var calls: [String] = []
            func validateMenuItem(_ item: NSMenuItem) -> Bool {
                calls.append("check")
                return true
            }
            @objc func startDictation(_ sender: Any?) { calls.append(sender is NSMenuItem ? "choose" : "no item") }
        }
        let target = Target()
        let menu = NSMenu(title: "Test")
        menu.addItem(withTitle: "Start Dictation…", action: Dictation.command, keyEquivalent: "").target = target
        let main = NSMenu()
        main.addItem(withTitle: "Test", action: nil, keyEquivalent: "").submenu = menu
        let previous = NSApp.mainMenu
        defer { NSApp.mainMenu = previous }
        NSApp.mainMenu = main
        target.calls = []
        Dictation.chooseMenuItem()
        #expect(target.calls.first == "check")
        #expect(target.calls.last == "choose")
        #expect(target.calls.filter { $0 == "choose" }.count == 1)
    }

    @Test func theCursorIsAnArrowWhileAPanelIsOpen() throws {
        let (controller, frame) = try launch()
        // Links from edge to edge, so there's always one behind the panel.
        let line = "https://example.com/" + String(repeating: "a", count: 40) + " "
        frame.editor.show(String(repeating: line, count: 60))
        controller.window.layoutIfNeeded()
        let textView = frame.editor.textView
        /// Does what AppKit does: every view that follows the mouse hears about it, covered or not.
        /// It only shows the text cursor in an active window, so here that's a crosshair, for "left alone".
        func cursor(at point: NSPoint, in view: NSView) throws -> NSCursor {
            let event = NSEvent.mouseEvent(
                with: .mouseMoved, location: view.convert(point, to: nil), modifierFlags: .command, timestamp: 0,
                windowNumber: controller.window.windowNumber, context: nil, eventNumber: 0, clickCount: 0,
                pressure: 0)
            NSCursor.crosshair.set()
            frame.mouseMoved(with: try #require(event))
            textView.mouseMoved(with: try #require(event))
            return NSCursor.current
        }
        func center(of view: NSView) -> NSPoint { NSPoint(x: view.bounds.midX, y: view.bounds.midY) }
        let link = NSPoint(x: textView.textContainerOrigin.x + 60, y: textView.textContainerOrigin.y + 8)
        #expect(textView.isUncovered(at: textView.convert(link, to: nil)))
        #expect(try cursor(at: link, in: textView) == .pointingHand)

        controller.toggleSettings()
        controller.window.layoutIfNeeded()
        let settings = try #require(frame.panel as? SettingsView)
        var covered: [NSView] = [settings, settings.loginSwitch, settings.onTopSwitch, settings.fontSizeStepper]
        covered += [settings.updateButton] + settings.swatches
        for view in covered {
            #expect(!textView.isUncovered(at: view.convert(center(of: view), to: nil)))
            #expect(try cursor(at: center(of: view), in: view) == .arrow)
        }
        // A click on the sheet closes the panel, so it isn't text for now.
        #expect(try cursor(at: link, in: textView) == .arrow)

        controller.toggleList()
        controller.window.layoutIfNeeded()
        let list = try #require(frame.panel)
        #expect(try cursor(at: center(of: list), in: list) == .arrow)
        let fields = list.subviews.compactMap { $0 as? NSTextField }.filter(\.isEditable)
        let field = try #require(fields.first)
        #expect(try cursor(at: center(of: field), in: field) == .crosshair)

        list.cancelOperation(nil)
        #expect(try cursor(at: link, in: textView) == .pointingHand)
    }

    @Test func settingsFitInTheSmallestWindow() throws {
        let (controller, frame) = try launch()
        controller.window.setFrame(NSRect(origin: .zero, size: controller.window.minSize), display: false)
        controller.toggleSettings()
        controller.window.layoutIfNeeded()
        let panel = try #require(frame.panel)
        #expect(panel.frame.height == panel.preferredHeight)
        #expect(frame.bounds.contains(panel.frame))
    }

    @Test func onlyTheAutoThemeFollowsTheMac() throws {
        func isDark(_ view: NSView) -> Bool {
            view.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        }
        let mac = NSApp.appearance
        defer { NSApp.appearance = mac }
        NSApp.appearance = NSAppearance(named: .aqua)

        let (controller, frame) = try launch()
        controller.toggleSettings()
        let settings = try #require(frame.panel as? SettingsView)
        func shown() -> ThemeChoice { ThemeChoice.allCases[settings.themeControl.selectedSegment] }
        #expect(shown() == .auto)
        #expect(!isDark(frame.editor))

        // Auto comes again at the end, to check that there's a way back to it.
        for theme in ThemeChoice.allCases + [.auto, .midnight] {
            let index = try #require(ThemeChoice.allCases.firstIndex(of: theme))
            settings.themeControl.selectedSegment = index
            press(settings.themeControl)
            let sheet = theme == .midnight ? Theme.midnightSheet : Theme.sheet
            let second = try launch()
            for name in [NSAppearance.Name.aqua, .darkAqua] {
                NSApp.appearance = NSAppearance(named: name)
                #expect(shown() == theme)
                for editor in [frame.editor, second.frame.editor] {
                    #expect(isDark(editor) == (theme == .auto ? name == .darkAqua : theme != .light))
                    #expect(editor.textView.backgroundColor == sheet)
                }
            }
        }
        // Midnight, the last one, is behind every color.
        for color in NoteColor.allCases {
            controller.changeColor(to: color)
            #expect(frame.editor.textView.backgroundColor == Theme.midnightSheet)
            let expected = color == .editor ? Theme.midnightSheet : color.nsColor
            #expect(frame.layer?.backgroundColor == expected.cgColor)
        }
    }

    @Test func changesMadeOutsideTheAppShowUp() throws {
        let (controller, frame) = try launch()
        type("before", in: frame)
        #expect(controller.save())
        let file = try #require(try NoteStore(directory: directory).notes.first).id
        try Data("after".utf8).write(to: directory.appending(path: file))
        controller.reloadFromDisk()
        #expect(frame.editor.textView.string == "after")
    }

    private func write(_ text: String, to id: String) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: directory.appending(path: id))
    }

    /// What's in the folder, by file name.
    private func files() throws -> [String: String] {
        let notes = try NoteStore(directory: directory).notes
        return Dictionary(uniqueKeysWithValues: notes.map { ($0.id, $0.text) })
    }

    /// Goes one up or down from the note that's selected in the list and opens that one.
    private func openNote(_ move: Selector, in frame: FrameView) throws {
        let list = try #require(frame.panel as? NoteListView)
        for key in [move, #selector(NSResponder.insertNewline(_:))] {
            #expect(list.control(NSTextField(), textView: NSTextView(), doCommandBy: key))
        }
    }

    @Test(arguments: [false, true])
    func theListOpensWhatIsInTheFileNow(afterComingBackToTheApp: Bool) throws {
        try write("old", to: "other-teal.txt")
        let (controller, frame) = try launch()
        controller.newNote()
        type("current", in: frame)
        controller.toggleList()
        try write("new", to: "other-teal.txt")
        if afterComingBackToTheApp {
            // Now the last one edited, so it's above the current note.
            controller.reloadFromDisk()
            try openNote(#selector(NSResponder.moveUp(_:)), in: frame)
        } else {
            try openNote(#selector(NSResponder.moveDown(_:)), in: frame)
        }
        #expect(frame.editor.textView.string == "new")
        type("x", in: frame)
        #expect(controller.save())
        #expect(try files()["other-teal.txt"] == "xnew")
        #expect(try files().count == 2)
    }

    @Test func theListKeepsUpWithTheFolder() throws {
        try write("one", to: "a-teal.txt")
        try write("two", to: "b-teal.txt")
        let (controller, frame) = try launch()
        let open = frame.editor.textView.string
        controller.toggleList()
        let height = try #require(frame.panel).preferredHeight
        try write("three", to: "c-teal.txt")
        controller.reloadFromDisk()
        #expect(try #require(frame.panel).preferredHeight > height)

        // A note that's gone can't be opened, and the one on screen stays.
        for id in ["a-teal.txt", "b-teal.txt", "c-teal.txt"] where try files()[id] != open {
            try FileManager.default.removeItem(at: directory.appending(path: id))
        }
        try openNote(#selector(NSResponder.moveDown(_:)), in: frame)
        #expect(frame.title == "That note isn't there anymore")
        #expect(frame.editor.textView.string == open)
        #expect(try files().count == 1)
    }

    @Test func typingKeepsWhatAnotherAppWrote() throws {
        try write("before", to: "note-teal.txt")
        let (controller, frame) = try launch()
        try write("from elsewhere", to: "note-teal.txt")
        type("mine ", in: frame)
        #expect(controller.save())
        #expect(try files() == ["note-teal.txt": "from elsewhere", "note-2-teal.txt": "mine before"])

        // Typing goes on in the copy, with its color, cursor and undo.
        #expect(frame.noteColor == .teal)
        #expect(frame.editor.textView.selectedRange() == NSRange(location: 5, length: 0))
        #expect(frame.editor.textView.undoManager?.canUndo == true)
        type("own ", in: frame)
        #expect(controller.prepareToQuit())
        #expect(try files() == ["note-teal.txt": "from elsewhere", "note-2-teal.txt": "mine own before"])
        #expect(try launch().frame.editor.textView.string == "mine own before")
    }

    @Test func anEmptyNoteThatAnotherAppFilledIsKept() throws {
        try write("", to: "inbox-teal.txt")
        let (controller, _) = try launch()
        try write("from elsewhere", to: "inbox-teal.txt")
        #expect(controller.prepareToQuit())
        #expect(try files() == ["inbox-teal.txt": "from elsewhere"])
    }

    @Test func voiceOverCanOpenANoteFromTheList() throws {
        let (controller, frame) = try launch()
        type("older", in: frame)
        controller.newNote()
        type("newer", in: frame)
        controller.toggleList()
        controller.window.layoutIfNeeded()
        func rows(in view: NSView) -> [NSView] {
            view.subviews.flatMap { $0.accessibilityLabel()?.hasPrefix("older,") == true ? [$0] : rows(in: $0) }
        }
        let row = try #require(frame.panel.map(rows)?.first)
        #expect(row.accessibilityPerformPress())
        #expect(frame.editor.textView.string == "older")
        #expect(frame.panel == nil)
    }

    @Test func mostOfTheTitleBarIsFreeForDragging() throws {
        let (controller, frame) = try launch()
        type("Short", in: frame)
        controller.window.layoutIfNeeded()
        #expect(frame.titleButton.frame.width < 80)
        type(String(repeating: "long ", count: 60), in: frame)
        controller.window.layoutIfNeeded()
        #expect(frame.titleButton.frame.maxX < frame.listButton.frame.minX)
        #expect(frame.savedMark.frame.minX >= frame.titleButton.frame.maxX)
        #expect(frame.savedMark.frame.maxX < frame.listButton.frame.minX)
        let mark = NSPoint(x: frame.savedMark.frame.midX, y: frame.savedMark.frame.midY)
        #expect(frame.hitTest(frame.convert(mark, to: frame.superview)) === frame)
    }
}

struct TextTests {
    private func kinds(_ text: String) -> [Highlighter.Kind: [String]] {
        let spans = Highlighter.spans(in: text, range: NSRange(location: 0, length: (text as NSString).length))
        return Dictionary(grouping: spans, by: \.kind).mapValues {
            $0.map { (text as NSString).substring(with: $0.range) }
        }
    }

    @Test func highlighting() {
        #expect(kinds("see https://a.com/b // later")[.comment] == ["// later"])
        #expect(kinds("https://a.com/b")[.comment] == nil)
        #expect(kinds("don't say \"hi\"")[.string] == ["\"hi\""])
        #expect(kinds("{\"a\": 1}")[.key] == ["\"a\""])
        #expect(kinds("- [x] done\n- [ ] open")[.done] == ["- [x] done"])
        #expect(kinds("# Title\n#tag")[.heading] == ["# Title"])
    }

    @Test func linksLeaveOutThePunctuationAroundThem() {
        func link(_ text: String) -> String? {
            WebLink.url(in: text, at: (text as NSString).range(of: "//").location)?.absoluteString
        }
        #expect(link("see https://a.com/b, then") == "https://a.com/b")
        #expect(link("(https://a.com/b).") == "https://a.com/b")
        #expect(link("https://a.com/Plop_(sound)") == "https://a.com/Plop_(sound)")
        #expect(link("[a](https://a.com/b?c=d#e)") == "https://a.com/b?c=d#e")
        #expect(link("file://etc/passwd") == nil)
        #expect(WebLink.url(in: "a https://a.com", at: 0) == nil)
    }

    @Test func updatesCompareVersionsAsNumbers() throws {
        func check(_ tag: String, _ current: String) throws -> Updates.Result {
            try Updates.result(from: Data(#"{"tag_name": "\#(tag)"}"#.utf8), currentVersion: current)
        }
        #expect(try check("v0.3.0", "0.3.0") == .upToDate)
        #expect(try check("v0.10.0", "0.9.1") == .available(version: "0.10.0"))
        #expect(try check("v0.2.1", "0.3.0") == .upToDate)
        #expect(throws: Updates.UnexpectedReply.self) { try check("nightly", "0.3.0") }
        #expect(throws: Updates.UnexpectedReply.self) {
            try Updates.result(from: Data("{}".utf8), currentVersion: "0.3.0")
        }
    }

    @Test func lineStarts() {
        #expect("".lineStarts == [0])
        #expect("a".lineStarts == [0])
        #expect("a\n".lineStarts == [0, 2])
        #expect("a\r\n\n🥚b".lineStarts == [0, 3, 4])
    }

    @Test func lineLookup() {
        #expect([0].lastIndex(notAfter: 0) == 0)
        #expect([0, 3, 4].lastIndex(notAfter: 2) == 0)
        #expect([0, 3, 4].lastIndex(notAfter: 3) == 1)
        #expect([0, 3, 4].lastIndex(notAfter: 99) == 2)
    }

    @Test func titles() {
        func title(_ text: String) -> String { Note(id: "a.txt", text: text, modified: .now).title }
        #expect(title("") == "New note")
        #expect(title(" \n#\n") == "New note")
        #expect(title("\r\n\n  ## Plans  \nmore") == "Plans")
        #expect(title(String(repeating: "x", count: 500)).count == 120)
    }

    @Test(arguments: NoteColor.allCases, [NSAppearance.Name.aqua, .darkAqua])
    func textIsReadableOnEveryColor(color: NoteColor, appearance: NSAppearance.Name) throws {
        func hex(_ color: NSColor) throws -> Int { try self.hex(color, in: appearance) }
        for background in [color.nsColor, color.rowSelection] {
            #expect(contrast(try hex(background), try hex(color.text)) >= 4.5)
        }
        // The editor's buttons are a solid color. The rest darken what's behind them, which helps white text.
        if color == .editor {
            #expect(contrast(try hex(color.buttonFill), try hex(color.text)) >= 4.5)
        } else {
            #expect(try hex(color.buttonFill.withAlphaComponent(1)) == 0)
            #expect(try hex(color.text) == 0xFFFFFF)
        }
        #expect(contrast(try hex(Theme.sheet), try hex(color.caret)) >= 3)
    }

    @Test func textIsReadableInMidnight() throws {
        func hex(_ color: NSColor) throws -> Int { try self.hex(color, in: .darkAqua) }
        let sheet = try hex(Theme.midnightSheet)
        for color in [Theme.text, Theme.dimText] + Highlighter.Kind.allCases.map(Theme.color) {
            #expect(contrast(sheet, try hex(color)) >= 4.5)
        }
        for color in NoteColor.allCases { #expect(contrast(sheet, try hex(color.caret)) >= 3) }
    }

    /// Colors are part of file names, so notes from before the editor color have to keep theirs.
    @Test func filesWithoutAColorKeepTheOneTheyHad() {
        let ids = ["todo.txt", "my.old note.txt", "ideas.txt", "a.txt", "b.txt", "c.txt", "d.txt"]
        #expect(
            ids.map { NoteColor(noteID: $0).rawValue } == ["pine", "teal", "rust", "violet", "rust", "teal", "cobalt"])
        #expect(NoteColor(noteID: "2026-12-27-170422-editor.txt") == .editor)
    }

    private func hex(_ color: NSColor, in appearance: NSAppearance.Name) throws -> Int {
        var resolved: NSColor?
        NSAppearance(named: appearance)?.performAsCurrentDrawingAppearance {
            resolved = color.usingColorSpace(.sRGB)
        }
        let rgb = try #require(resolved)
        return [rgb.redComponent, rgb.greenComponent, rgb.blueComponent].reduce(0) {
            $0 << 8 | Int(($1 * 255).rounded())
        }
    }

    private func contrast(_ a: Int, _ b: Int) -> Double {
        func luminance(_ hex: Int) -> Double {
            let parts = [16, 8, 0].map { shift -> Double in
                let value = Double(hex >> shift & 0xFF) / 255
                return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * parts[0] + 0.7152 * parts[1] + 0.0722 * parts[2]
        }
        let (high, low) = (max(luminance(a), luminance(b)), min(luminance(a), luminance(b)))
        return (high + 0.05) / (low + 0.05)
    }
}
