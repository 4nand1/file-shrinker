#!/bin/sh
# Builds Shahagch.app (ad-hoc signed) without Xcode.
set -e
cd "$(dirname "$0")"
# Universal: Apple silicon and Intel.
for arch in arm64 x86_64; do swift build -c release --triple "$arch-apple-macosx13.4"; done
rm -rf Shahagch.app
mkdir -p Shahagch.app/Contents/MacOS Shahagch.app/Contents/Resources
cp AppIcon.icns Shahagch.app/Contents/Resources/
lipo -create -output Shahagch.app/Contents/MacOS/Shahagch \
    .build/arm64-apple-macosx/release/Shahagch .build/x86_64-apple-macosx/release/Shahagch
cat > Shahagch.app/Contents/Info.plist <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>io.github.4nand1.shahagch</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundleName</key><string>Shahagch</string>
<key>CFBundleExecutable</key><string>Shahagch</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.4.0</string>
<key>LSMinimumSystemVersion</key><string>13.4</string>
<key>CFBundleDocumentTypes</key><array><dict>
<key>CFBundleTypeRole</key><string>Viewer</string>
<key>LSHandlerRank</key><string>Alternate</string>
<key>LSItemContentTypes</key><array><string>public.image</string><string>com.adobe.pdf</string></array>
</dict></array>

</dict></plist>
PLIST
codesign --force -s - Shahagch.app
echo "Built Shahagch.app"
