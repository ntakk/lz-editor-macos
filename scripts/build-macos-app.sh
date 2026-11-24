#!/usr/bin/env bash
# Build a signed (ad-hoc) "LZ Editor.app" bundle for macOS.
#
# Usage:
#   scripts/build-macos-app.sh           # writes target/macos-app/LZ Editor.app
#   scripts/build-macos-app.sh --install # also copies to ~/Applications if absent
#
# Does not overwrite an existing ~/Applications/LZ Editor.app or anything in /Applications.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="LZ Editor"
BUNDLE_ID="com.touryutamane.lz-editor"
OUT_DIR="$ROOT/target/macos-app"
APP="$OUT_DIR/${APP_NAME}.app"
INSTALL_DEST="${HOME}/Applications/${APP_NAME}.app"
DO_INSTALL=0

if [[ "${1:-}" == "--install" ]]; then
  DO_INSTALL=1
elif [[ -n "${1:-}" ]]; then
  echo "Usage: $0 [--install]" >&2
  exit 2
fi

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "This script must be run on macOS." >&2
  exit 1
fi

VERSION="$(awk -F\" '/^version = / { print $2; exit }' "$ROOT/Cargo.toml")"
if [[ -z "$VERSION" ]]; then
  echo "Could not read version from Cargo.toml" >&2
  exit 1
fi

echo "==> cargo build --release"
cd "$ROOT"
if command -v mise >/dev/null 2>&1; then
  # Ensure the mise-managed toolchain is visible even in a non-login shell.
  eval "$(mise activate bash)" 2>/dev/null || true
fi
cargo build --release

BIN="$ROOT/target/release/lz"
if [[ ! -x "$BIN" ]]; then
  echo "missing release binary: $BIN" >&2
  exit 1
fi

echo "==> assembling ${APP}"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# Rasterize assets/lz-editor.svg to a 1024x1024 PNG via AppKit, then build an .icns.
WORK="$(mktemp -d "${TMPDIR:-/tmp}/lz-editor-app.XXXXXX")"
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

cat > "$WORK/rasterize.swift" <<'SWIFT'
import AppKit
import Foundation

guard CommandLine.argc >= 3 else {
    fputs("usage: rasterize.swift src.svg dest.png [size]\n", stderr)
    exit(1)
}
let src = URL(fileURLWithPath: CommandLine.arguments[1])
let dest = URL(fileURLWithPath: CommandLine.arguments[2])
let dim = CommandLine.arguments.count > 3 ? (Int(CommandLine.arguments[3]) ?? 1024) : 1024
guard let img = NSImage(contentsOf: src) else {
    fputs("failed to load image: \(src.path)\n", stderr)
    exit(2)
}
guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: dim,
    pixelsHigh: dim,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    fputs("failed to create bitmap\n", stderr)
    exit(3)
}
rep.size = NSSize(width: dim, height: dim)
NSGraphicsContext.saveGraphicsState()
guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else {
    fputs("failed to create graphics context\n", stderr)
    exit(4)
}
NSGraphicsContext.current = ctx
NSColor.clear.set()
ctx.cgContext.clear(CGRect(x: 0, y: 0, width: dim, height: dim))
img.draw(
    in: NSRect(x: 0, y: 0, width: dim, height: dim),
    from: .zero,
    operation: .sourceOver,
    fraction: 1.0
)
NSGraphicsContext.restoreGraphicsState()
guard let data = rep.representation(using: .png, properties: [:]) else {
    fputs("failed to encode png\n", stderr)
    exit(5)
}
try data.write(to: dest)
SWIFT

PNG1024="$WORK/icon-1024.png"
swift "$WORK/rasterize.swift" "$ROOT/assets/lz-editor.svg" "$PNG1024" 1024

ICONSET="$WORK/lz-editor.iconset"
mkdir -p "$ICONSET"
# iconutil expects these exact filenames.
sips -z 16 16     "$PNG1024" --out "$ICONSET/icon_16x16.png" >/dev/null
sips -z 32 32     "$PNG1024" --out "$ICONSET/icon_16x16@2x.png" >/dev/null
sips -z 32 32     "$PNG1024" --out "$ICONSET/icon_32x32.png" >/dev/null
sips -z 64 64     "$PNG1024" --out "$ICONSET/icon_32x32@2x.png" >/dev/null
sips -z 128 128   "$PNG1024" --out "$ICONSET/icon_128x128.png" >/dev/null
sips -z 256 256   "$PNG1024" --out "$ICONSET/icon_128x128@2x.png" >/dev/null
sips -z 256 256   "$PNG1024" --out "$ICONSET/icon_256x256.png" >/dev/null
sips -z 512 512   "$PNG1024" --out "$ICONSET/icon_256x256@2x.png" >/dev/null
sips -z 512 512   "$PNG1024" --out "$ICONSET/icon_512x512.png" >/dev/null
sips -z 1024 1024 "$PNG1024" --out "$ICONSET/icon_512x512@2x.png" >/dev/null
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/lz-editor.icns"

cp "$BIN" "$APP/Contents/MacOS/lz"
cat > "$APP/Contents/MacOS/lz-editor" <<'WRAP'
#!/bin/bash
# Finder-launched apps often start with cwd=/. Use $HOME so the 2-pane filer
# and "untitled" paths are reasonable when no file argument is given.
set -euo pipefail
BIN="$(cd "$(dirname "$0")" && pwd)/lz"
if [[ $# -eq 0 ]]; then
  case "$(pwd)" in
    /|"/Applications"|/Network|/*Applications)
      cd "$HOME"
      ;;
  esac
fi
exec "$BIN" "$@"
WRAP
chmod 755 "$APP/Contents/MacOS/lz" "$APP/Contents/MacOS/lz-editor"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleDisplayName</key>
  <string>${APP_NAME}</string>
  <key>CFBundleExecutable</key>
  <string>lz-editor</string>
  <key>CFBundleIconFile</key>
  <string>lz-editor</string>
  <key>CFBundleIdentifier</key>
  <string>${BUNDLE_ID}</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>${APP_NAME}</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>${VERSION}</string>
  <key>CFBundleVersion</key>
  <string>${VERSION}</string>
  <key>LSApplicationCategoryType</key>
  <string>public.app-category.developer-tools</string>
  <key>LSMinimumSystemVersion</key>
  <string>13.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSSupportsAutomaticGraphicsSwitching</key>
  <true/>
  <key>CFBundleDocumentTypes</key>
  <array>
    <dict>
      <key>CFBundleTypeName</key>
      <string>Text Document</string>
      <key>CFBundleTypeRole</key>
      <string>Editor</string>
      <key>LSHandlerRank</key>
      <string>Alternate</string>
      <key>CFBundleTypeExtensions</key>
      <array>
        <string>txt</string>
        <string>md</string>
        <string>markdown</string>
        <string>rs</string>
        <string>py</string>
        <string>json</string>
        <string>xml</string>
        <string>toml</string>
        <string>sh</string>
        <string>c</string>
        <string>h</string>
        <string>cc</string>
        <string>cpp</string>
        <string>hpp</string>
      </array>
      <key>LSItemContentTypes</key>
      <array>
        <string>public.plain-text</string>
        <string>public.text</string>
        <string>public.source-code</string>
        <string>public.json</string>
        <string>public.xml</string>
        <string>net.daringfireball.markdown</string>
        <string>public.shell-script</string>
        <string>public.python-script</string>
        <string>public.c-source</string>
        <string>public.c-header</string>
      </array>
    </dict>
  </array>
</dict>
</plist>
PLIST

# Ad-hoc signature as requested; do not enable App Sandbox (would block file IO).
echo "==> codesign (ad-hoc)"
codesign --force --deep --sign - --timestamp=none "$APP"
codesign --verify --verbose=2 "$APP"

echo "==> built ${APP}"
echo "    version ${VERSION}"
echo "    id ${BUNDLE_ID}"

if [[ "$DO_INSTALL" -eq 1 ]]; then
  mkdir -p "$(dirname "$INSTALL_DEST")"
  if [[ -e "$INSTALL_DEST" ]]; then
    echo "Not overwriting existing ${INSTALL_DEST}" >&2
    echo "The newly built bundle is at: ${APP}" >&2
    exit 0
  fi
  echo "==> installing to ${INSTALL_DEST}"
  ditto "$APP" "$INSTALL_DEST"
  echo "Installed. Launch with: open \"${INSTALL_DEST}\""
fi
