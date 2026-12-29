#!/usr/bin/env bash
# Build a sandboxed, Hardened Runtime "LZ Editor.app" from the Swift/AppKit sources.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REPO="$(cd "$ROOT/.." && pwd)"
APP_NAME="LZ Editor"
OUT_DIR="$REPO/target/macos-native-app"
APP="$OUT_DIR/${APP_NAME}.app"
BIN_NAME="LZEditor"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "This script must be run on macOS." >&2
  exit 1
fi

echo "==> swift build -c release"
cd "$ROOT"
swift build -c release

BIN="$ROOT/.build/release/${BIN_NAME}"
if [[ ! -x "$BIN" ]]; then
  echo "missing release binary: $BIN" >&2
  exit 1
fi

echo "==> assembling ${APP}"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/${BIN_NAME}"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
cp "$REPO/LICENSE" "$APP/Contents/Resources/LICENSE"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/lz-editor-native.XXXXXX")"
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

if [[ -f "$REPO/assets/lz-editor.svg" ]]; then
  cat > "$WORK/rasterize.swift" <<'SWIFT'
import AppKit
let src = URL(fileURLWithPath: CommandLine.arguments[1])
let dest = URL(fileURLWithPath: CommandLine.arguments[2])
let dim = 1024
guard let img = NSImage(contentsOf: src) else { exit(2) }
guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: dim, pixelsHigh: dim,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
) else { exit(3) }
rep.size = NSSize(width: dim, height: dim)
NSGraphicsContext.saveGraphicsState()
guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else { exit(4) }
NSGraphicsContext.current = ctx
NSColor.clear.set()
ctx.cgContext.clear(CGRect(x: 0, y: 0, width: dim, height: dim))
img.draw(in: NSRect(x: 0, y: 0, width: dim, height: dim), from: .zero, operation: .sourceOver, fraction: 1.0)
NSGraphicsContext.restoreGraphicsState()
guard let data = rep.representation(using: .png, properties: [:]) else { exit(5) }
try data.write(to: dest)
SWIFT
  PNG1024="$WORK/icon-1024.png"
  swift "$WORK/rasterize.swift" "$REPO/assets/lz-editor.svg" "$PNG1024"
  ICONSET="$WORK/lz-editor.iconset"
  mkdir -p "$ICONSET"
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
fi

# Sign in a temporary directory: synced folders can reattach FinderInfo mid-build.
STAGE="$WORK/${APP_NAME}.app"
ditto --norsrc --noextattr "$APP" "$STAGE"
rm -rf "$APP"

echo "==> strip extended attributes"
xattr -cr "$STAGE"

echo "==> codesign (ad-hoc, sandbox, hardened runtime)"
codesign --force --deep --sign - --timestamp=none \
  --entitlements "$ROOT/Resources/LZEditor.entitlements" \
  --options runtime \
  "$STAGE"
codesign --verify --verbose=2 "$STAGE"
mv "$STAGE" "$APP"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP" >/dev/null 2>&1 || true

echo "==> built ${APP}"
echo "    Launch: open -a \"${APP}\""
echo "    Open:   open -a \"${APP}\" /path/to/file.txt"
