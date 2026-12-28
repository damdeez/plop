import AppKit

/// The menu bar, built in code because the app has no storyboard.
@MainActor
enum MainMenu {
    static func make(for controller: NotesController) -> NSMenu {
        let windowMenu = windowMenu()
        NSApp.windowsMenu = windowMenu

        let main = NSMenu()
        let menus = [
            appMenu(), fileMenu(controller), editMenu(), viewMenu(controller), colorMenu(controller), windowMenu,
        ]
        for menu in menus {
            main.addItem(submenu(menu))
        }
        return main
    }

    private static func appMenu() -> NSMenu {
        menu(
            "Plop",
            [
                item("About Plop", #selector(NSApplication.orderFrontStandardAboutPanel(_:))),
                .separator(),
                item("Open at Login", #selector(AppDelegate.toggleOpenAtLogin)),
                .separator(),
                item("Hide Plop", #selector(NSApplication.hide(_:)), "h"),
                item("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
                item("Show All", #selector(NSApplication.unhideAllApplications(_:))),
                .separator(),
                item("Quit Plop", #selector(NSApplication.terminate(_:)), "q"),
            ])
    }

    private static func fileMenu(_ controller: NotesController) -> NSMenu {
        let trash = item(
            "Move to Trash", #selector(NotesController.moveToTrash),
            // Not ⌘⌫, which deletes to the start of the line while typing.
            "\u{8}", [.command, .shift], target: controller)
        return menu(
            "File",
            [
                item("New Note", #selector(NotesController.newNote), "n", target: controller),
                item("All Notes", #selector(NotesController.toggleList), "b", target: controller),
                .separator(),
                item(
                    "Show in Finder", #selector(NotesController.showInFinder), "r", [.command, .shift],
                    target: controller),
                trash,
                .separator(),
                item("Close", #selector(NSWindow.performClose(_:)), "w"),
            ])
    }

    private static func editMenu() -> NSMenu {
        let find = menu(
            "Find",
            [
                findItem("Find…", .showFindInterface, "f"),
                findItem("Find and Replace…", .showReplaceInterface, "f", [.command, .option]),
                findItem("Find Next", .nextMatch, "g"),
                findItem("Find Previous", .previousMatch, "g", [.command, .shift]),
            ])
        return menu(
            "Edit",
            [
                // AppKit handles these two without declaring them, so there's no #selector to use.
                item("Undo", Selector(("undo:")), "z"),
                item("Redo", Selector(("redo:")), "z", [.command, .shift]),
                .separator(),
                item("Cut", #selector(NSText.cut(_:)), "x"),
                item("Copy", #selector(NSText.copy(_:)), "c"),
                item("Paste", #selector(NSText.paste(_:)), "v"),
                item("Select All", #selector(NSText.selectAll(_:)), "a"),
                .separator(),
                submenu(find),
            ])
    }

    private static func viewMenu(_ controller: NotesController) -> NSMenu {
        // Lets ⌘= work without Shift.
        let biggerWithoutShift = item("Bigger Text", #selector(NotesController.biggerText), "=", target: controller)
        biggerWithoutShift.isHidden = true
        biggerWithoutShift.allowsKeyEquivalentWhenHidden = true
        return menu(
            "View",
            [
                item("Bigger Text", #selector(NotesController.biggerText), "+", target: controller),
                biggerWithoutShift,
                item("Smaller Text", #selector(NotesController.smallerText), "-", target: controller),
                item("Default Text Size", #selector(NotesController.defaultTextSize), "0", target: controller),
            ])
    }

    private static func colorMenu(_ controller: NotesController) -> NSMenu {
        menu(
            "Color",
            NoteColor.allCases.map { color in
                let item = item(color.name, #selector(NotesController.changeColor(_:)), target: controller)
                item.representedObject = color
                item.image = NSImage(size: NSSize(width: 14, height: 14), flipped: false) { rect in
                    color.nsColor.setFill()
                    NSBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 1)).fill()
                    return true
                }
                return item
            })
    }

    private static func windowMenu() -> NSMenu {
        menu(
            "Window",
            [
                item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"),
                item("Zoom", #selector(NSWindow.performZoom(_:))),
            ])
    }

    // MARK: Building blocks

    private static func menu(_ title: String, _ items: [NSMenuItem]) -> NSMenu {
        let menu = NSMenu(title: title)
        items.forEach(menu.addItem)
        return menu
    }

    private static func submenu(_ menu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
        item.submenu = menu
        return item
    }

    private static func item(
        _ title: String, _ action: Selector, _ key: String = "",
        _ modifiers: NSEvent.ModifierFlags = .command, target: AnyObject? = nil
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        item.target = target
        return item
    }

    private static func findItem(
        _ title: String, _ action: NSTextFinder.Action, _ key: String,
        _ modifiers: NSEvent.ModifierFlags = .command
    ) -> NSMenuItem {
        let item = item(title, #selector(NSTextView.performTextFinderAction(_:)), key, modifiers)
        item.tag = action.rawValue
        return item
    }
}
