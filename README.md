<img src="docs/images/icon.png" width="96" alt="Plop's icon: a dark sheet with colored lines of text, set in a blue frame">

# Plop

A small macOS scratchpad that looks like a code editor and keeps what you type. Plop a thought down, close the window, and it's there next time.

<img src="docs/images/note.png" width="680" alt="A note with a checklist and a JSON snippet, in a raspberry frame with line numbers">

*Made-up notes.*

- **Saves itself.** No save button, no file names. Plop reopens on the note you left, with the cursor where it was.
- **Every note has its own color.** It fills the window's frame, so you can tell which note you're in at a glance. Plop picks one of six for a new note. You can change it in Settings, or have the frame match the editor.
- **Made for lists.** Return starts the next item, and a click checks it off.
- **Takes dictation.** The microphone in the title bar starts macOS dictation at the cursor, and stops it again.
- **Plain text.** Each note is a `.txt` file on your Mac, and your notes are never sent anywhere. Plop only goes online when you check for updates or open a link.
- **Light, dark or midnight.** It follows your Mac's setting, or you can pick a theme in Settings: Light, Dark or Midnight, which is nearly black.

Inspired by [Boop](https://github.com/IvanMathy/Boop).

## Download

Needs macOS 14 or later, on Apple silicon or Intel.

1. Download `Plop.zip` from the [latest release](https://github.com/damdeez/plop/releases/latest).
2. Open the zip and drag Plop to your Applications folder.
3. Open Plop. It's notarized by Apple, so macOS only asks whether you want to open something from the internet.

Or with [Homebrew](https://brew.sh):

```bash
brew install --cask damdeez/tap/plop
```

Notes stay on the Mac they were written on. They don't sync.

## Build it yourself

Needs macOS 14+ and Xcode or its Command Line Tools with Swift 6.

```bash
./scripts/install.sh
```

This builds the app, puts it in `/Applications` and opens it.

## Shortcuts

| | |
| --- | --- |
| ⌘N | New note |
| ⌘B | All notes: type to search, ↑ ↓ to move, Return to open |
| ⇧⌘⌫ | Move the note to the Trash |
| ⌘F | Find in the note |
| ⇧⌘U | Check or uncheck the item, same as clicking its box |
| ⌘-click | Open a link |
| ⌘+ ⌘- ⌘0 | Text size |
| ⇧⌘R | Show the note in Finder |
| ⌘, | Settings |

<img src="docs/images/all-notes.png" width="680" alt="The list of all notes, each with its color, line count, title and when it was last edited">

The number beside each note is how many lines it has.

## What gets colored

Headings (`# `), list markers, `- [ ]` and `- [x]` items, `// comments`, `"strings"`, `` `code` ``, JSON keys, numbers, links, and TODO, FIXME, NOTE and XXX.

## Where notes live

In `~/Library/Application Support/Plop/Notes`, one plain text file per note. Typing is saved within a third of a second. When you pause, a checkmark by the title shows that it's saved. Any UTF-8 `.txt` file you put there shows up as a note. If another app changes a note while you're typing in it, Plop keeps both versions. Notes with nothing in them are removed when you leave them.

## Development

Swift 6 and AppKit, with no dependencies.

```bash
swift test
swift format lint --strict -r Sources Tests scripts Package.swift
```

`./scripts/build.sh` makes `build/Plop.app` without installing it. The icon is drawn by `scripts/make-icon.swift`. [AGENTS.md](AGENTS.md) says where things are and what to watch out for. It's written for coding agents, but it works for people too.

To try things without touching your own notes, set `PLOP_NOTES_DIR` to another folder.

To put out a new version, change `VERSION` in `scripts/build.sh` in a pull request. Once it's merged, from an up-to-date `main`:

```bash
./scripts/package.sh
gh release create v0.7.1 build/Plop.zip --generate-notes
```

`package.sh` signs the app and has Apple notarize it, which takes an Apple Developer account. The top of the script says what it needs.

Then put the new version and the zip's checksum (`shasum -a 256 build/Plop.zip`) in the [Homebrew tap](https://github.com/damdeez/homebrew-tap/blob/main/Casks/plop.rb).

## Contributing

This is a personal project, kept small on purpose. Bug reports and small fixes are welcome, though I may not get to everything. For a new feature, open an issue first.

Changes to `main` go through a pull request. It needs passing tests and the maintainer's approval.

For a security problem, see [SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE)
