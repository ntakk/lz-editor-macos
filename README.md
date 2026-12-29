# LZ Editor for Mac

**[English](README.md) | [日本語](README.ja.md)**

**A VZ Editor-inspired native macOS text editor & 2-pane filer, written in Swift and AppKit.**

> LZ Editor for Mac is an unofficial derivative of the original [LZ Editor](https://github.com/TouryuTamane/lz-editor) by Touryu Tamane. It is unrelated to the original VZ Editor, and its VZ compatibility is partial.

---

## Screenshots

### Editor Mode

![LZ Editor for Mac - Editor Mode](docs/screenshots/editor.png)

---

## Why LZ Editor for Mac?

[LZ Editor](https://github.com/TouryuTamane/lz-editor) brings the feel of the classic VZ Editor to Linux desktops. **LZ Editor for Mac** reimplements it as a **native macOS application (Swift + AppKit)**, so you can use the same diamond cursor movement, instant `ESC` 2-pane filer, multi-buffer switching, and PC-98-style navy interface on your Mac.

- `Control` keeps the VZ-style operations, while `Command` provides the standard macOS shortcuts.
- Japanese input uses the standard macOS input sources, and opening, saving, and printing use the standard macOS panels.
- The app is packaged as a regular `.app` bundle that runs inside the App Sandbox.

> **Note**: The app's user interface, including its menus, is in Japanese.

---

## Features

- **Native macOS Application**  
  Built with Swift and AppKit and shipped as `LZ Editor.app`. Open files with Finder's **Open With** or by dropping them on the app icon.
- **Classic PC-98 / VZ Editor Aesthetic**  
  Deep navy (`#081838`) background, crisp white & cyan monospace text, line numbers, newline (`↵`) & `[EOF]` markers, top status bar, and a 2-block `F1`–`F10` function key guide bar (both keyboard & mouse clickable).
- **Japanese Text & Inline IME Input**  
  Renders text in Menlo with the system Hiragino fonts for Japanese. Shows composition text inline at the cursor and positions the candidate window next to it.
- **Shift_JIS (CP932) & UTF-8**  
  Files that are not valid UTF-8 open as Shift_JIS (CP932) and are saved in their original encoding and line endings. PC-98 box-drawing codes and the MS-DOS EOF marker are preserved. When a character cannot be stored in Shift_JIS, you can save as UTF-8 or replace it with `?`.
- **Authentic VZ Keybindings**  
  Diamond cursor (`Control+E/S/D/X`), word jump (`Control+A/F`), two-stroke commands (`Control+Q` → `S`/`D`, `Control+K` → `D`/`Q`/`V`), line deletion (`Control+Y`), and character deletion (`Control+G`).
- **Instant `ESC` 2-Pane Filer**  
  Press `ESC` to switch between the editor and a dual-pane file manager with independent folders, multi-file marking (`Space`), sorting, and file operations (copy, move, delete, rename, create file/folder).
- **Real-Time Font Size Scaling**  
  Zoom in, out, or reset (`Control++` / `Control+-` / `Control+0`, the same keys with `Command`, or the `[-] 16pt [+]` buttons in the status bar) across both the editor and the filer.
- **Markdown Edit / View Mode Toggle**  
  Press `Control+P`, `Control+K` → `V`, or `Option+P`, or click `[EDIT]`/`[VIEW]` in the status bar of a Markdown file, to switch between editing and a preview of headings, bold/italic/code, code blocks, lists/tasks, quotes, rules, links, and tables.
- **Menu Bars, Undo/Redo, Clipboard & Dynamic Title Bar**  
  An in-window VZ-navy menu bar (`ファイル` / `編集` / `ツール` / `About`) works alongside the macOS menu bar. Includes Undo/Redo and Cut/Copy/Paste, where copy and cut act on the current line when nothing is selected. The window title shows the current filename, unsaved marker (`*`), or the active filer folder.
- **Search & Replace with Live Highlights (v0.3.0)**  
  Open the bottom search bar with `Control+Q` → `F` or `Command+F` for incremental search, a case-sensitivity toggle (`Aa`), highlighted matches, and a `current / total` counter. `Control+L` or `Command+G` continues the search after the bar is closed. `Control+Q` → `A` or `Option+Command+F` adds the replace row. Opening Replace on a multi-line selection turns on **`選択範囲内` (Replace in Selection)**. Replace All can be reverted with a single Undo.
- **Saved Settings & `80×24` Grid Sizing (v0.3.0)**  
  Open Settings with `Command+,` to set the base font size, the startup columns and rows (default `80×24`), word wrap, and the visibility of line numbers, newline marks, and whitespace marks. The initial window size fits the configured grid, and settings are kept between launches.
- **Newline / Full-Width Space / Tab Markers & Word Wrap (v0.3.0)**  
  Show newline symbols (`↵`) and whitespace markers (full-width space `□` / tab `›`). Toggle word wrap from Settings or the `ツール` menu; vertical cursor movement then follows the wrapped rows.
- **Range Selection & Rectangular (Box) Selection (v0.3.0)**  
  Extend a selection with `Shift` + arrow keys, `Home`/`End`, `PageUp`/`PageDown`, a mouse drag, or `Shift` + click. `Option` + drag or `Option+Shift+↑`/`↓` starts a display-column-based rectangular selection. Selected text can be copied, cut, deleted, or overwritten.
- **Unsaved Changes Confirmation**  
  Quitting with unsaved changes asks whether to save, discard, or cancel, and closing a modified buffer asks for confirmation. Closing the last buffer leaves a fresh empty one.
- **Two-Stroke `^Q` Quit & Buffer-Close Commands (v0.3.0)**  
  `Control+Q` enters the `^Q-` waiting state shown in the status bar (`ESC` cancels). `^Q` → `Q` or `X` quits the app, and `^Q` → `C` closes the current buffer.
- **Source Code & Markdown Printing (v0.3.0)**  
  Press `Command+P` or `Control+Q` → `P` to choose **Source Code** with or without line numbers, or **Formatted Markdown** on a white page, then print through the standard macOS print dialog.
- **Multi-Buffer Tabs & Quick Buffer Switching (v0.3.0)**  
  A tab bar appears when 2 or more buffers are open. Modified buffers are shown in bold with `*`, and the active tab has a `×` close button. Each buffer remembers its cursor and scroll position. Use `Control+W` to cycle, `Control+Tab` to return to the previously used buffer, and `Control+B` or `一覧 ⌃B` to open the buffer list with encodings and line counts.
- **Keyboard Macro Recording, Playback & History (v0.3.0)**  
  - **Recording (`Option+Command+R`)**: A red **`● REC`** badge appears while typing, committed IME text, deletions, cursor movement, selections, and clipboard operations are recorded. Undo/Redo is disabled during recording, and an empty recording keeps the previous macro.
  - **Playback & History (`Option+Command+P` / `Option+Command+M`)**: Replay the latest macro, or choose one of the last 10 from the history list. One Undo reverts a whole playback. History lasts until the app quits.
- **VZ-Compatible Macros (v0.4.0)**  
  Load a `.DEF` file you provide with `Option+Command+O` and run its macros from the list (`Option+Command+V`) or with the keys the file assigns (`^X`, `^Q X`, `^K X`, `@X` as `Option+X`, and `F1`–`F10`). The interpreter runs 16-bit expressions, control flow, subroutines, waits, key input, editing commands, pop-up menus, and messages. `Command+.` stops a running macro, and one Undo reverts its unsaved edits. `VZ.DEF` and other original VZ definition files are not included.
  The DEF files you load are remembered with bookmarks and load again at the next launch; use **ツール > VZ DEF を解除** to drop them. `* F` sets the function key bar labels (with a Shift row), `* C` names commands and binds them to `F1`–`F10` and to the `^Q`, `^K`, and `[ESC]` prefixes, and `* O` sets tab width (`Ta`), line numbers (`Dl`), newline marks (`Dc`), whitespace marks (`Dt`), the EOF mark (`De`), auto-indent (`Ei`), and read-only mode (`RO`). Macros can ask for text with `&g` and confirmation with `&a`, and can jump to a line (`#J`), append to a file (`#A`), and rename the file (`#82`). `Option+Command+E` copies the last keyboard macro in `VZ.DEF` format.

  > **Caution**: VZ macros can overwrite and save files, so use only trusted `.DEF` files. Undo does not reverse a save that has already been written to disk.

- **Go to Line, Append, and Rename (v0.4.0)**  
  Jump to a line with `Command+L` or `Control+Q J`. The File menu appends the buffer to another file and renames the current file; the Tools menu toggles read-only mode and auto-indent.
- **Sandboxed by Default**  
  Runs with the App Sandbox and the Hardened Runtime and only accesses files and folders you choose. See [Security](#security).

---

## Keybindings & Mouse Operations

`Control` is for VZ-style operations and `Command` is for standard macOS shortcuts. After `Control+Q` or `Control+K`, the second key also works while holding `Control`, and `ESC` cancels the prefix.

> **Note (Function Keys)**: On Mac keyboards you may need to hold `fn` (Globe) with `F1`–`F10`. Change this in **System Settings > Keyboard > Keyboard Shortcuts > Function Keys**.

### Editor Mode

| Key / Mouse | Action |
| :--- | :--- |
| `Control+E` / `S` / `D` / `X` | Diamond cursor Up / Left / Right / Down (scrolls Up / Down in Markdown view) |
| `Shift` + `↑`/`↓`/`←`/`→` / `Home` / `End` / `PageUp` / `PageDown` | Extend / shrink range selection |
| Left-drag / `Shift` + Click | Mouse drag selection / extend selection |
| `Option` + Left-drag / `Option+Shift` + `↑`/`↓` | Rectangular (box) selection; adjust with `Option+Shift` + arrow keys |
| `Option+←` / `→` (`+Shift`) | Move by word (extend selection by word) |
| `Control+A` / `Control+F` / `F7` / `F8` | Move word Left / Right |
| `Control+Q` → `S` / `D` (`F4` / `F5` / `Home` / `End`) | Line start / Line end |
| `Control+Q` → `R` | Jump to document top |
| `Control+Q` → `Control+C` | Jump to document bottom |
| `Control+R` / `PageUp` / `PageDown` | Page Up / Down |
| `Control+Q` → `F` | Open search bar (`Return`: next, `Shift+Return`: previous, `ESC`: close) |
| `Control+Q` → `A` | Open replace bar (`Tab`: switch field, `Return` in replace field: replace one, `Command+Return` / `Control+Return`: replace all) |
| `Control+L` (`Control+Shift+L`) | Repeat search next (previous) |
| `Control+Y` / `F6` | Delete current line |
| `Control+G` / `fn+Delete` | Delete character at cursor (or delete selection) |
| `Delete` / `Control+H` | Delete previous character (or delete selection) |
| `Return` / `Control+M` | Insert newline |
| `Control+C` / `Control+V` | Copy / Paste |
| `Control+W` (`Control+Shift+W`) | Switch to next (previous) buffer |
| `Control+Tab` | Toggle between the current and previously used buffer |
| `Control+B` | Open buffer list (`↑`/`↓` + `Return` or `1`–`9` to jump) |
| `Control+P` / `Control+K` → `V` / `Option+P` | Toggle Markdown Edit / View mode |
| `Control++` / `Control+-` / `Control+0` | Zoom font size in / out / reset |
| `Control+K` → `D` / `F10` | Save (Save As for an unnamed buffer) |
| `Control+Q` → `P` | Open print options |
| `Control+Q` → `C` | Close current buffer |
| `Control+Q` → `Q` / `X` | Quit the app (asks about unsaved changes) |
| `ESC` / `Control+K` → `Q` / `F9` | Switch to 2-pane filer (`ESC` first closes the search bar or cancels a prefix) |
| `F1` | Show keybinding help (`ESC` to close) |
| `F2` / `F3` | New buffer / Open file |

### macOS Shortcuts

| Key | Action |
| :--- | :--- |
| `Command+N` / `O` | New buffer / Open file |
| `Command+S` / `Shift+Command+S` | Save / Save As |
| `Command+W` | Close current buffer |
| `Command+P` | Open print options |
| `Command+Q` | Quit the app |
| `Command+A` | Select all |
| `Command+C` / `X` / `V` | Copy / Cut / Paste (cut and copy act on the current line without a selection) |
| `Command+Z` / `Shift+Command+Z` | Undo / Redo |
| `Command+F` / `Option+Command+F` | Open search bar / replace bar |
| `Command+G` / `Shift+Command+G` | Find next / previous |
| `Command+←` / `→` (`+Shift`) | Line start / end (extend selection) |
| `Command+↑` / `↓` (`+Shift`) | Document top / bottom (extend selection) |
| `Option+Command+R` | Start / stop keyboard macro recording |
| `Option+Command+P` | Play back the latest keyboard macro |
| `Option+Command+M` | Open macro history (`↑`/`↓` + `Return` or `1`–`9` to play) |
| `Option+Command+O` | Load a VZ `.DEF` file |
| `Option+Command+V` | Open the VZ macro list (stops a running macro) |
| `Command+.` | Stop the running VZ macro |
| `Option+Command+E` | Copy the last keyboard macro as `VZ.DEF` |
| `Command+L` / `Control+Q J` | Go to a line |
| `Command++` / `Command+-` / `Command+0` | Zoom font size in / out / reset |
| `Command+,` | Open Settings |

### 2-Pane Filer Mode

| Key / Mouse | Action |
| :--- | :--- |
| `Control+E` / `Control+X` (`↑` / `↓`) | Move file cursor Up / Down |
| `PageUp` (`Control+R`) / `PageDown` / `Home` / `End` | Page Up / Page Down / Top / Bottom |
| `Tab` | Toggle Left / Right pane |
| `Control+S` / `Control+D` (`←` / `→`) | Focus Left / Right pane |
| Click | Focus a pane and select an entry |
| `Return` / `Control+M` / Double-click | Enter folder or open file in a buffer |
| `Delete` / `Control+H` | Go to parent folder (`..`) |
| `Space` | Toggle file mark & move down |
| `Control++` / `Control+-` / `Control+0` | Zoom font size in / out / reset |
| `F1` | Show filer help |
| `F2` / `F3` / `F7` | Rename / Create new file / Create folder |
| `F4` / `F5` / `F6` | Copy / Move (to opposite pane) / Delete |
| `F8` | Cycle sort order (Name / Date / Size / Ext) |
| `ESC` / `F9` | Return to Editor |
| `Command+P` / `Control+Q` → `P` | Print the current buffer |
| `Control+Q` → `C` | Close current buffer |
| `Control+Q` → `Q` / `X` / `F10` | Quit the app (asks about unsaved changes) |

---

## Usage

### Opening Files

| Method | Action |
| :--- | :--- |
| Finder > **Open With** > `LZ Editor` | Open the file in the editor |
| Drop files on the `LZ Editor` icon | Open one or more files |
| `open -a "/Applications/LZ Editor.app" FILE...` | Open files from Terminal and hand them to the running app |

```bash
open -a "/Applications/LZ Editor.app" ~/Documents/memo.txt
```

> **Note**: A file passed through `open --args` may be blocked by the App Sandbox. Use `open -a` as shown above.

### Folder Access for the Filer

The App Sandbox limits which folders the filer can read. If no access has been granted and you launch the app without a file, it asks you to choose a folder. You can choose or change that folder at any time from `ファイル` > `フォルダへのアクセスを許可...` (Grant Folder Access) in the macOS menu bar. The choice is remembered for later launches.

---

## Installation

A prebuilt `arm64` build for Apple silicon Macs is available on the [GitHub Releases](https://github.com/ntakk/lz-editor-macos/releases) page.

1. Download `LZ-Editor-<version>-macos-arm64.zip` and its `.sha256` file.
2. Verify the download:

   ```bash
   cd ~/Downloads
   shasum -a 256 -c LZ-Editor-<version>-macos-arm64.zip.sha256
   ```

3. Double-click the zip to extract `LZ Editor.app`, and drag it into the **Applications** folder.

### Gatekeeper Note (Ad-hoc Signed Build)

> **Caution**: This app is ad-hoc signed and is not notarized by Apple, so macOS Gatekeeper blocks it the first time you open it. Open only builds downloaded from the [official releases of this repository](https://github.com/ntakk/lz-editor-macos/releases).

- **macOS 15 (Sequoia) and later**: Try to open the app once and dismiss the warning. Then open **System Settings > Privacy & Security**, click **Open Anyway** next to the LZ Editor message, and confirm with **Open Anyway**.
- **macOS 13 (Ventura) and 14 (Sonoma)**: `Control`-click `LZ Editor.app` in Finder, choose **Open**, and then click **Open** in the dialog.

You can also remove the quarantine attribute in Terminal:

```bash
xattr -dr com.apple.quarantine "/Applications/LZ Editor.app"
```

---

## Requirements & Build

### Requirements

- macOS 13 (Ventura) or later
- Apple silicon Mac for the prebuilt `arm64` release
- Xcode or the Xcode Command Line Tools with Swift 5.9 or later *(only needed when building from source)*

### Build from Source

```bash
git clone https://github.com/ntakk/lz-editor-macos.git
cd lz-editor-macos/macos

# Run tests
swift test

# Build LZ Editor.app
./scripts/build-app.sh

# Launch
open -a "../target/macos-native-app/LZ Editor.app"
open -a "../target/macos-native-app/LZ Editor.app" ../examples/welcome_ja.txt

# Install
ditto "../target/macos-native-app/LZ Editor.app" "/Applications/LZ Editor.app"
```

`build-app.sh` creates a release build for your Mac's architecture and signs it ad hoc with the App Sandbox and Hardened Runtime. You can also copy `target/macos-native-app/LZ Editor.app` into **Applications** in Finder. Distributing your own build without the Gatekeeper warning requires Developer ID signing and notarization.

### Project Layout

| Path | Contents |
| :--- | :--- |
| `macos/Sources/LZEditorCore/` | Text buffer, selections, search, encodings, filer, Markdown parser, macros, and path checks |
| `macos/Sources/LZEditorCore/Macro/` | VZ-compatible macro language: DEF decoding, lexer, parser, `* C`/`* F`/`* O` sections, interpreter, editor bridge, and keyboard macro export |
| `macos/Sources/LZEditorApp/` | AppKit interface, input handling, settings, and printing |
| `macos/Resources/` | `Info.plist` and entitlements |
| `macos/Tests/` | Unit tests |
| `macos/scripts/build-app.sh` | App bundle build script |
| `.github/workflows/release.yml` | Release workflow |

### Security

- The App Sandbox and Hardened Runtime are enabled. File and folder access comes from Open/Save panels, Finder open events, and saved security-scoped bookmarks.
- Rename and create operations accept only a single file or folder name and reject `..`, `/`, and control characters.
- Files larger than 32 MiB are not opened.
- Markdown and About links open only `http` and `https` URLs.
- The app does not spawn a shell, and VZ macros cannot run shell or DOS commands.
- VZ macros can overwrite and save files that are already open, and Undo does not reverse a save already written to disk. Use only trusted `.DEF` files. Macros use selection panels to open or append to other files. Renaming a file asks you for the new name. A macro stops after 2,000,000 steps without user input.

### Publishing a Release

Push a `v<version>` tag to run `.github/workflows/release.yml`. It tests and builds the app and attaches the zip and its SHA-256 to the GitHub release. The tag must match `CFBundleShortVersionString` in `macos/Resources/Info.plist`. If a release for that tag already exists, the workflow keeps it and only adds the zip when it is missing.

---

## Roadmap / TODO

### Completed (up to v0.4.0)

- [x] **v0.2.0**: Native macOS editor with the diamond cursor and VZ-style keys, `ESC` 2-pane filer, multiple buffers, Markdown view, font scaling, App Sandbox, and opening files from Finder
- [x] **v0.3.0**: Range selection & standard macOS shortcuts, search & replace, saved settings & whitespace markers, word wrap, rectangular selection, buffer tabs & buffer list, `^Q` close & quit, Shift_JIS (CP932), printing, and keyboard macros
- [x] **v0.4.0**: VZ-compatible `.DEF` macros (UTF-8 / Shift_JIS) with editing commands, pop-up menus, and `&g`/`&a` prompts, DEF commands, function keys, and options, remembered DEF files, go to line, append, rename, and `VZ.DEF` export

### Planned

- [ ] **EUC-JP support** — Open and save EUC-JP encoded text files

---

## Upstream & Acknowledgements

LZ Editor for Mac is based on **LZ Editor**, created and published by **Touryu Tamane**.

- Original repository: <https://github.com/TouryuTamane/lz-editor>
- Author: [Touryu Tamane](https://github.com/TouryuTamane)
- License: [MIT License](LICENSE) © 2026 Touryu Tamane
- Base commit: [`adab5d2`](https://github.com/TouryuTamane/lz-editor/commit/adab5d2b9cf97fb468be8c7661bcca8fd0c246c4)
- Referenced upstream features: v0.3.0–v0.8.0 (range selection, search and replace, settings, word wrap, rectangular selection, buffer switching, Shift_JIS, printing, keyboard macros, VZ-compatible macros)

Thank you, Touryu Tamane, for releasing LZ Editor as open source. The diamond cursor, the 2-pane filer, and the PC-98 aesthetic come from the original project and have been reimplemented here in Swift for macOS.

---

## License

[MIT License](LICENSE) © 2026 Touryu Tamane
