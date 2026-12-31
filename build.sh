#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP="${APP_PATH:-$ROOT/HushGlow.app}"
BIN="$APP/Contents/MacOS/HushGlow"

mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$ROOT/.build/cache"
cp "$ROOT/Info.plist" "$APP/Contents/Info.plist"
if [ -f "$ROOT/AppIcon.icns" ]; then
    cp "$ROOT/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi
if [ -d "$ROOT/Resources" ]; then
    rm -rf "$APP/Contents/Resources"/*.lproj
    for lproj in "$ROOT"/Resources/*.lproj; do
        [ -d "$lproj" ] && cp -R "$lproj" "$APP/Contents/Resources/"
    done
fi

swiftc -target "$(uname -m)-apple-macos14.0" -module-cache-path "$ROOT/.build/cache" -Osize -whole-module-optimization \
    -framework Cocoa \
    -framework ApplicationServices \
    -framework ServiceManagement -framework CoreWLAN -framework CoreLocation -framework Network \
    "$ROOT"/Sources/*.swift \
    -o "$BIN"

strip -u -r "$BIN"
codesign --force --sign "${SIGN_ID:--}" "$APP"

echo "Built: $APP"
du -sh "$APP"
ls -lh "$BIN"
