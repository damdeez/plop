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
        #expect(reopened.notes.first?.ink == note.ink)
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

    @Test func newNotesUseEveryInkBeforeRepeating() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try NoteStore(directory: directory)
        for _ in Ink.allCases {
            var note = store.makeNote()
            note.text = "x"
            try store.save(note)
        }
        #expect(Set(store.notes.map(\.ink)).count == Ink.allCases.count)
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
        for button in [frame.titleButton, frame.listButton] {
            let point = root.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), from: button)
            #expect(root.hitTest(root.superview?.convert(point, from: root) ?? point) === button)
        }
    }
}

struct TextTests {
    private func kinds(_ text: String) -> [Highlighter.Kind: [String]] {
        let spans = Highlighter.spans(in: text, range: NSRange(location: 0, length: (text as NSString).length))
        return Dictionary(grouping: spans, by: \.kind).mapValues { $0.map { (text as NSString).substring(with: $0.range) } }
    }

    @Test func highlighting() {
        #expect(kinds("see https://a.com/b // later")[.comment] == ["// later"])
        #expect(kinds("https://a.com/b")[.comment] == nil)
        #expect(kinds("don't say \"hi\"")[.string] == ["\"hi\""])
        #expect(kinds("{\"a\": 1}")[.key] == ["\"a\""])
        #expect(kinds("- [x] done\n- [ ] open")[.done] == ["- [x] done"])
        #expect(kinds("# Title\n#tag")[.heading] == ["# Title"])
    }

    @Test func lineStarts() {
        #expect(GutterView.lineStarts(in: "") == [0])
        #expect(GutterView.lineStarts(in: "a") == [0])
        #expect(GutterView.lineStarts(in: "a\n") == [0, 2])
        #expect(GutterView.lineStarts(in: "a\r\n\n🥚b") == [0, 3, 4])
    }

    @Test(arguments: Ink.allCases) func whiteTextIsReadableOnInk(ink: Ink) {
        #expect(contrast(ink.hex, 0xFFFFFF) >= 4.5)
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
