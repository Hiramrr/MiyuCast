#!/bin/bash
# Uso: ./build.sh            → compila build/MiyuCast.app
#      ./build.sh install    → además lo copia a /Applications y lo abre
set -euo pipefail
cd "$(dirname "$0")"

(cd core-rs && cargo build --release --quiet)
swift build -c release
APP=build/MiyuCast.app
rm -rf "$APP" build/AppIcon.iconset
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/MiyuCast "$APP/Contents/MacOS/"
strip -x "$APP/Contents/MacOS/MiyuCast"
cp Resources/Info.plist "$APP/Contents/"
cp Resources/AppIcon.png "$APP/Contents/Resources/"
cp -R Resources/Fonts "$APP/Contents/Resources/"
cp -R Resources/ProviderLogos Resources/ServiceLogos "$APP/Contents/Resources/"
.build/release/MiyuCast --iconset build/AppIcon.iconset
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP" >/dev/null
echo "✓ $APP ($(du -sh "$APP" | cut -f1))"

if [[ "${1:-}" == "install" ]]; then
    pkill -x MiyuCast 2>/dev/null || true
    rm -rf /Applications/MiyuCast.app
    cp -R "$APP" /Applications/
    open /Applications/MiyuCast.app
    echo "✓ Instalado en /Applications — pulsa tu atajo"
fi
