#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p build/Pico.app/Contents/{MacOS,Resources} build/cache
cp Resources/Pico.icns build/Pico.app/Contents/Resources/
A=build/Pico.app
cat Sources/Pico.swift Sources/rig.swift > build/main.swift
cp Sources/Pico.metal "$A/Contents/Resources/"
swiftc -O -target arm64-apple-macosx14.0 -module-cache-path build/cache build/main.swift -o "$A/Contents/MacOS/Pico"
python3 - <<'PY'
import plistlib
with open('build/Pico.app/Contents/Info.plist','wb') as f:
 plistlib.dump(dict(CFBundleName='Pico',CFBundleIdentifier='local.pico.cat',CFBundleExecutable='Pico',CFBundlePackageType='APPL',CFBundleIconFile='Pico',CFBundleShortVersionString='7.30',CFBundleVersion='88',LSUIElement=False,LSMinimumSystemVersion='14.0',NSHighResolutionCapable=True),f)
PY
codesign --force --sign - "$A"
