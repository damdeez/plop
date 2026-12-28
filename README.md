<img src="docs/images/icon.png" width="96" alt="Plop's icon: a dark sheet with colored lines of text, set in a blue frame">

# Plop

A small macOS scratchpad that looks like a code editor and keeps what you type. Plop a thought down, close the window, and it's there next time.

<img src="docs/images/note.png" width="680" alt="A note with a checklist and a JSON snippet, in a raspberry frame with line numbers">

*Made-up notes.*

- **Saves itself.** No save button, no file names. Plop reopens on the note you left, with the cursor where it was.
- **Every note has its own color.** It fills the window's frame, so you can tell which note you're in at a glance. Plop picks one of six for a new note, and you can change it in Settings.
- **Plain text.** Each note is a `.txt` file on your Mac. Nothing is sent anywhere.
- **Light and dark.** It follows your Mac's setting.

Inspired by [Boop](https://github.com/IvanMathy/Boop).

## Download

Needs macOS 14 or later, on Apple silicon or Intel.

1. Download `Plop.zip` from the [latest release](https://github.com/damdeez/plop/releases/latest).
2. Open the zip and drag Plop to your Applications folder.
3. Open Plop. macOS blocks it the first time, because it isn't notarized by Apple.
4. Go to System Settings > Privacy & Security, scroll down and click **Open Anyway**. You only do this once per version.

If a company manages the Mac, it may not allow step 4. Ask IT rather than working around it.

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
| ⌘+ ⌘- ⌘0 | Text size |
| ⇧⌘R | Show the note in Finder |
| ⌘, | Settings |

## Settings

Click the gear at the top right, or choose **Plop > Settings…**. That's where you have Plop open at login, change the text size and pick this note's color.

<img src="docs/images/all-notes.png" width="680" alt="The list of all notes, each with its color, line count, title and when it was last edited">

The number beside each note is how many lines it has.

## What gets colored

Headings (`# `), list markers, `- [ ]` and `- [x]` items, `// comments`, `"strings"`, `` `code` ``, JSON keys, numbers, links, and TODO, FIXME, NOTE and XXX.

## Where notes live

In `~/Library/Application Support/Plop/Notes`, one plain text file per note. Typing is saved within a third of a second. Any UTF-8 `.txt` file you put there shows up as a note. Notes with nothing in them are removed when you leave them.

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
gh release create v0.2.0 build/Plop.zip --generate-notes
```

## Contributing

This is a personal project, kept small on purpose. Bug reports and small fixes are welcome, though I may not get to everything. For a new feature, open an issue first.

Changes to `main` go through a pull request. It needs passing tests and the maintainer's approval.

For a security problem, see [SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE)
