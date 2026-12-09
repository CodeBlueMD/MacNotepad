<p align="center">
  <img src="docs/screenshots/icon.png" width="128" alt="MacNotepad icon">
</p>

<h1 align="center">MacNotepad</h1>

<p align="center">
  A fast, native macOS text editor and Markdown notepad inspired by the modern Windows 11 Notepad — with integrated tabs, live Markdown formatting, rich copy/paste, Focus Mode, and Notepad++-style line tools.
</p>

<p align="center">
  <img src="docs/screenshots/notepad-dark.png" alt="MacNotepad in Dark Mica theme showing the integrated two-row tab and formatting toolbar with live Markdown styling">
</p>

## Highlights

- **Windows 11 Notepad two-row chrome.** Integrated titlebar tabs with `+` new tab, connected `File / Edit / View` menus, formatting toolbar (`H1`, lists, `B`, `I`, `S`, link, table, clear formatting), and quick writing tools.
- **Live Markdown as you type.** Headings, **bold**, *italic*, ~~strikethrough~~, ==highlights==, `inline code`, clickable checkboxes (`[ ]` / `[x]`), tables, quotes, links, and `#tags` are styled live while keeping the file plain Markdown.
- **Rich copy & paste.** `⌘V` converts clipboard HTML/RTF (headings, bold, italic, links, lists) into Markdown; `⇧⌘V` pastes plain text without formatting; `⌘C` copies both plain text and formatted HTML/RTF for Mail, Word, or Notes; `⌥⌘\` clears formatting.
- **Notepad++-style editing.** Duplicate, delete, move, sort, deduplicate, and comment lines; smart list continuation (`Enter`) and indent/outdent (`Tab` / `⇧Tab`); auto-closing brackets; regex Find & Replace; and encoding / line-ending conversion.
- **Never lose text.** Hot Exit preserves unsaved tabs across restarts, reloads files changed on disk (or prompts if you have unsaved edits), and refuses to overwrite rich document files (`.docx`, `.pdf`, `.rtf`, etc.) with plain text.
- **Native Mac integration.** Full menu bar, Finder "Open With", Open Recent, drag-and-drop, Print (`⌘P`), Apple Intelligence Writing Tools (macOS 15+), the `mnp` CLI tool, `macnotepad://` URLs, and Light, Dark Mica, Dark, and System themes.

## Light Theme & Live Markdown

<p align="center">
  <img src="docs/screenshots/notepad-light.png" alt="MacNotepad in Light theme showing live-styled Markdown, checkboxes, and tags">
</p>

- **Smart lists & to-dos.** Press <kbd>Enter</kbd> on a bulleted list, numbered list, checklist, or block quote to continue it; press <kbd>Enter</kbd> on an empty item to exit; use <kbd>Tab</kbd> / <kbd>⇧</kbd><kbd>Tab</kbd> to indent or outdent. Click any `[ ]` or press <kbd>⌘</kbd><kbd>↩</kbd> to toggle a checkbox.
- **One-click formatting.** Use the toolbar, right-click context menu, or keyboard shortcuts for Headings 1–6, Bold, Italic, Strikethrough, Highlight, Inline Code, Links, 2×2 / 3×3 / 4×4 Tables, Dividers, Today's Date, and Clear Formatting.

## Find & Replace

<p align="center">
  <img src="docs/screenshots/find-and-replace.png" alt="MacNotepad floating Find and Replace bar highlighting live matches">
</p>

- Press <kbd>⌘</kbd><kbd>F</kbd> for the floating Find & Replace bar with live match highlighting, match counter, **Match Case** (`Aa`), **Whole Word** (`W`), **Regular Expression** (`.*`), Replace, and Replace All.
- Navigate matches with <kbd>⌘</kbd><kbd>G</kbd> / <kbd>⇧</kbd><kbd>⌘</kbd><kbd>G</kbd>, jump to any line with <kbd>⌘</kbd><kbd>L</kbd>, and press <kbd>Esc</kbd> to return straight to the editor.

## Focus Mode

<p align="center">
  <img src="docs/screenshots/focus-mode.png" alt="MacNotepad Focus Mode hiding tabs, toolbar, and status bar for distraction-free writing">
</p>

- Press <kbd>⌥</kbd><kbd>⌘</kbd><kbd>F</kbd> to hide the tab bar, toolbar, and status bar and center the writing column for distraction-free writing.

## Editing & Document Tools

- **Line tools.** Duplicate (<kbd>⇧</kbd><kbd>⌘</kbd><kbd>D</kbd>), delete (<kbd>⇧</kbd><kbd>⌘</kbd><kbd>K</kbd>), move up/down (<kbd>⌥</kbd><kbd>↑</kbd> / <kbd>⌥</kbd><kbd>↓</kbd>), toggle comment (<kbd>⌘</kbd><kbd>/</kbd>), indent/outdent (<kbd>⌘</kbd><kbd>]</kbd> / <kbd>⌘</kbd><kbd>[</kbd>), and go to line (<kbd>⌘</kbd><kbd>L</kbd>).
- **Text tools (`🪄`).** Sort lines (A → Z), remove duplicate lines, trim trailing whitespace, UPPERCASE, lowercase, Title Case, and insert today's date.
- **Encodings & line endings.** Auto-detects UTF-8 (with or without BOM), UTF-16 LE/BE, Windows-1252, Latin-1, and more; reopen or convert encodings and switch between Unix (`LF`) and Windows (`CRLF`) line endings from the status bar or **Document** menu.
- **Large files.** Files over 2 MB automatically switch to fast plain-text mode so typing stays instant.

## Automation

**`mnp` command.** Install from **Document ▸ Install Command Line Tool (mnp)…**:

```bash
mnp notes.md
mnp Sources/App.swift:42
git log | mnp
```

**`macnotepad://` links** work from Shortcuts, Raycast, Alfred, or scripts:

| Link | Does |
| --- | --- |
| `macnotepad://new?title=Idea.md&text=Hello` | Open a new tab with text |
| `macnotepad://open?path=/path/to/file&line=12` | Open a file at a specific line |

## Keyboard Shortcuts

| Action | Shortcut |
| --- | --- |
| New Tab / Close Tab / Reopen Closed Tab | <kbd>⌘</kbd><kbd>N</kbd> · <kbd>⌘</kbd><kbd>W</kbd> · <kbd>⇧</kbd><kbd>⌘</kbd><kbd>T</kbd> |
| Save / Save As / Save All / Print | <kbd>⌘</kbd><kbd>S</kbd> · <kbd>⇧</kbd><kbd>⌘</kbd><kbd>S</kbd> · <kbd>⌥</kbd><kbd>⌘</kbd><kbd>S</kbd> · <kbd>⌘</kbd><kbd>P</kbd> |
| Paste / Paste without Formatting | <kbd>⌘</kbd><kbd>V</kbd> · <kbd>⇧</kbd><kbd>⌘</kbd><kbd>V</kbd> |
| Bold / Italic / Strikethrough / Highlight / Code / Link | <kbd>⌘</kbd><kbd>B</kbd> · <kbd>⌘</kbd><kbd>I</kbd> · <kbd>⇧</kbd><kbd>⌘</kbd><kbd>X</kbd> · <kbd>⇧</kbd><kbd>⌘</kbd><kbd>H</kbd> · <kbd>⌘</kbd><kbd>E</kbd> · <kbd>⌘</kbd><kbd>K</kbd> |
| Body, Heading 1–3, Checklist, Bullets, Numbers, Quote | <kbd>⌥</kbd><kbd>⌘</kbd><kbd>0</kbd> – <kbd>7</kbd> |
| Toggle Checkbox / Clear Formatting / Insert Date | <kbd>⌘</kbd><kbd>↩</kbd> · <kbd>⌥</kbd><kbd>⌘</kbd><kbd>\</kbd> · <kbd>⇧</kbd><kbd>⌘</kbd><kbd>;</kbd> |
| Find & Replace / Next / Previous / Go to Line | <kbd>⌘</kbd><kbd>F</kbd> · <kbd>⌘</kbd><kbd>G</kbd> · <kbd>⇧</kbd><kbd>⌘</kbd><kbd>G</kbd> · <kbd>⌘</kbd><kbd>L</kbd> |
| Focus Mode / Word Wrap / Show Invisibles | <kbd>⌥</kbd><kbd>⌘</kbd><kbd>F</kbd> · <kbd>⌥</kbd><kbd>⌘</kbd><kbd>Z</kbd> · <kbd>⌥</kbd><kbd>⌘</kbd><kbd>I</kbd> |
| Next / Previous Tab, Tab 1–9 | <kbd>⇧</kbd><kbd>⌘</kbd><kbd>]</kbd> · <kbd>⇧</kbd><kbd>⌘</kbd><kbd>[</kbd> · <kbd>⌘</kbd><kbd>1</kbd>–<kbd>9</kbd> |
| Zoom In / Out / Actual Size | <kbd>⌘</kbd><kbd>=</kbd> · <kbd>⌘</kbd><kbd>-</kbd> · <kbd>⌘</kbd><kbd>0</kbd> |

## Install

1. Download `MacNotepad-macOS-Universal-DMG` from the latest [GitHub Actions run](../../actions), or build it from source below.
2. Open `MacNotepad.dmg` and drag **MacNotepad.app** to Applications.
3. The app is ad-hoc signed; the first time you open it, right-click and choose **Open**.

Requires macOS 14 Sonoma or later, on Apple silicon or Intel.

## Build from Source

```bash
swift test
./scripts/package-app.sh
```

`./scripts/package-app.sh` builds a fresh release binary, bundles `build/MacNotepad.app` (with icon, file types, and URL scheme), ad-hoc signs it, and creates `build/MacNotepad.dmg`.

**Demo notes.** `scripts/make-demo-notes.sh <dir>` generates sample notes so you can run or screenshot the app without touching your own notes:

```bash
MACNOTEPAD_DATA_DIR=<dir> build/MacNotepad.app/Contents/MacOS/MacNotepad
```

## Where Your Data Lives

| What | Where |
| --- | --- |
| Saved notes | `~/Documents/MacNotepad` (configurable in Settings) |
| Unsaved tabs & preferences | `~/Library/Application Support/MacNotepad/` |

## License

MIT. See [LICENSE](LICENSE).
