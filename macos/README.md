# LZ Editor (Swift / AppKit)

Native macOS rewrite of LZ Editor. It follows the behavior of the original LZ Editor: VZ keybindings, diamond cursor, ESC 2-pane filer, multi-buffer editing, Markdown view, and the PC-98 navy UI.

## Build

```bash
swift test
./scripts/build-app.sh
open -a "../target/macos-native-app/LZ Editor.app"
open -a "../target/macos-native-app/LZ Editor.app" ../examples/welcome_ja.txt
```

## Security

- App Sandbox is enabled. File and folder access comes from Open/Save panels, Finder open events, and persisted security-scoped bookmarks.
- The 2-pane filer requests folder permission on first launch.
- Rename and create operations accept a single path component only (`..`, `/`, and control characters are rejected).
- Files larger than 32 MiB are refused.
- Markdown and About links open only `http` and `https` URLs.
- The app does not spawn a shell.
