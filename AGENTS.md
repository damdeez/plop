# Working on Plop

Plop is a small macOS scratchpad: AppKit, Swift 6, Swift Package Manager, no dependencies. Keep it small. Ask before adding a dependency, a setting or anything that uses the network.

## Commands

```bash
swift build
swift test
swift format -i -r Sources Tests scripts Package.swift              # format
swift format lint --strict -r Sources Tests scripts Package.swift   # must be clean
./scripts/build.sh                                                  # makes build/Plop.app
```

`./scripts/install.sh` replaces the copy in `/Applications` and restarts it. Don't run it unless asked.

`main` only changes through pull requests, which check the formatting, run the tests and build the app on GitHub. Work on a branch, and leave merging to the maintainer.

## Never touch real notes

A person's notes are in `~/Library/Application Support/Plop/Notes`. To run the app while working on it, point it somewhere else:

```bash
open -n --env PLOP_NOTES_DIR=/tmp/plop-notes build/Plop.app
```

This copy still shares its settings, such as the last open note and the text size, with an installed Plop.

## Where things are

| File | What it does |
| --- | --- |
| `AppDelegate.swift` | Launching and quitting |
| `MainMenu.swift` | Menus and shortcuts |
| `LoginItem.swift` | Opening at login |
| `Dictation.swift` | Starting and stopping macOS dictation |
| `NotesController.swift` | Ties the window to the notes: saving, switching, trashing |
| `NoteStore.swift` | Reads and writes the files |
| `Note.swift`, `NoteColor.swift`, `Lines.swift` | Plain values and text helpers, no AppKit |
| `FrameView.swift` | The colored frame and title bar |
| `SavedMark.swift` | The checkmark that draws itself by the title |
| `EditorView.swift`, `GutterView.swift` | The editor and its line numbers |
| `CodeTextView.swift` | What Return and clicks do in lists, checkboxes and links |
| `ListItem.swift`, `WebLink.swift` | Finding list items and links in a line, no AppKit |
| `Updates.swift` | Looks up the latest release, the only code that goes online |
| `Highlighter.swift` | Which text gets which color |
| `PanelView.swift` | What the two panels below share |
| `NoteListView.swift` | The ⌘B list |
| `SettingsView.swift` | The ⌘, settings |
| `Theme.swift` | Every color and font |

## Rules that aren't obvious from the code

- **Never lose text.** If a save fails, the text stays on screen, the title bar says so, and leaving the note or quitting is held back. Keep that true for anything that changes the current note.
- **Other apps can change the files too.** `NoteStore` looks at a file again before it writes to it or removes it, and never replaces or deletes text it hasn't read. Keep both versions instead.
- **A note's file name is its identity.** It ends in the color's name, like `2026-12-27-170422-teal.txt`. Changing a note's color renames its file, and must never replace another one. Renaming a `NoteColor` case changes the color of existing notes.
- **The editor uses TextKit 1**, because the gutter needs `NSLayoutManager`. Don't switch it to TextKit 2 without replacing the gutter.
- **Highlighting runs in `willProcessEditing`**, before AppKit picks fallback fonts. In `didProcessEditing` it makes emoji and other scripts disappear.
- **Highlighting rules stay within one line**, since only edited lines are colored again.
- **Typing has to stay fast in long notes.** Anything that runs on each keystroke shouldn't walk through the whole text as Swift characters.
- **Positions in text are UTF-16 offsets**, as in `NSRange`, not `String` indices.
- **The text on every note color has to be readable**, at 4.5:1 or better, in light mode, dark mode and the Midnight theme. Tests check this.
- **The Midnight theme is dark mode with a darker sheet.** The window is set to dark mode and only the sheet's color is its own, so use `Theme.sheet(isMidnight:)` for anything that has to match the sheet.

## Style

Follow the [Swift API Design Guidelines](https://www.swift.org/documentation/api-design-guidelines/). `swift format` settles the layout, using `.swift-format`. Comments say why, not what. Text in the app is plain and in sentence case.

Add a test for each bug you fix. A test run only passed if it ends with "Test run with … passed": exit code 0 alone can mean it stopped early. Dragging the window and clicking in the title bar need checking by hand with a real mouse.
