import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: NotesController!
    private var terminationSignal: DispatchSourceSignal?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let directory = NoteStore.defaultDirectory
        do {
            controller = NotesController(store: try NoteStore(directory: directory))
        } catch {
            let alert = NSAlert()
            alert.alertStyle = .critical
            alert.messageText = "Plop can't open its notes folder"
            alert.informativeText = "\(directory.path)\n\n\(error.localizedDescription)"
            alert.addButton(withTitle: "Quit")
            alert.runModal()
            exit(1)
        }
        NSApp.mainMenu = makeMenu()
        controller.showWindow()
        controller.scrollToCursor()
        NSApp.activate()

        // Being asked to stop from a terminal or script counts as quitting, so it saves too.
        signal(SIGTERM, SIG_IGN)
        terminationSignal = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        terminationSignal?.setEventHandler { MainActor.assumeIsolated { NSApp.terminate(nil) } }
        terminationSignal?.resume()
    }

    func applicationDidBecomeActive(_ notification: Notification) { controller?.reloadFromDisk() }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let controller, !controller.canQuit() else { return .terminateNow }
        // Closing the window is what quits the app, so bring it back.
        controller.showWindow()
        return .terminateCancel
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    // MARK: Menus

    private func makeMenu() -> NSMenu {
        let main = NSMenu()

        add("Plop", to: main, [
            item("About Plop", #selector(NSApplication.orderFrontStandardAboutPanel(_:))),
            .separator(),
            item("Hide Plop", #selector(NSApplication.hide(_:)), "h"),
            item("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
            item("Show All", #selector(NSApplication.unhideAllApplications(_:))),
            .separator(),
            item("Quit Plop", #selector(NSApplication.terminate(_:)), "q"),
        ])
        add("File", to: main, [
            item("New Note", #selector(NotesController.newNote), "n", target: controller),
            item("All Notes", #selector(NotesController.toggleList), "b", target: controller),
            .separator(),
            item("Show in Finder", #selector(NotesController.showInFinder), "r", [.command, .shift], target: controller),
            // Not ⌘⌫, which deletes to the start of the line while typing.
            item("Move to Trash", #selector(NotesController.moveToTrash), "\u{8}", [.command, .shift], target: controller),
            .separator(),
            item("Close", #selector(NSWindow.performClose(_:)), "w"),
        ])
        let find = NSMenuItem(title: "Find", action: nil, keyEquivalent: "")
        find.submenu = NSMenu(title: "Find")
        for (title, key, modifiers, action) in [
            ("Find…", "f", NSEvent.ModifierFlags.command, NSTextFinder.Action.showFindInterface),
            ("Find and Replace…", "f", [.command, .option], .showReplaceInterface),
            ("Find Next", "g", .command, .nextMatch),
            ("Find Previous", "g", [.command, .shift], .previousMatch),
        ] {
            let entry = item(title, #selector(NSTextView.performTextFinderAction(_:)), key, modifiers)
            entry.tag = action.rawValue
            find.submenu?.addItem(entry)
        }
        add("Edit", to: main, [
            item("Undo", Selector(("undo:")), "z"),
            item("Redo", Selector(("redo:")), "z", [.command, .shift]),
            .separator(),
            item("Cut", #selector(NSText.cut(_:)), "x"),
            item("Copy", #selector(NSText.copy(_:)), "c"),
            item("Paste", #selector(NSText.paste(_:)), "v"),
            item("Select All", #selector(NSText.selectAll(_:)), "a"),
            .separator(),
            find,
        ])
        // Lets ⌘= work without Shift.
        let biggerWithoutShift = item("Bigger Text", #selector(NotesController.biggerText), "=", target: controller)
        biggerWithoutShift.isHidden = true
        biggerWithoutShift.allowsKeyEquivalentWhenHidden = true
        add("View", to: main, [
            item("Bigger Text", #selector(NotesController.biggerText), "+", target: controller),
            biggerWithoutShift,
            item("Smaller Text", #selector(NotesController.smallerText), "-", target: controller),
            item("Default Text Size", #selector(NotesController.defaultTextSize), "0", target: controller),
        ])
        NSApp.windowsMenu = add("Window", to: main, [
            item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"),
            item("Zoom", #selector(NSWindow.performZoom(_:))),
        ])
        return main
    }

    @discardableResult
    private func add(_ title: String, to main: NSMenu, _ items: [NSMenuItem]) -> NSMenu {
        let menu = NSMenu(title: title)
        items.forEach(menu.addItem)
        let holder = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        holder.submenu = menu
        main.addItem(holder)
        return menu
    }

    private func item(
        _ title: String, _ action: Selector, _ key: String = "",
        _ modifiers: NSEvent.ModifierFlags = .command, target: AnyObject? = nil
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        item.target = target
        return item
    }
}
