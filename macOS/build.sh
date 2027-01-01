#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

version="${DAWPRESENCE_VERSION:-0.1.0}"
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "DAWPRESENCE_VERSION must have the form major.minor.patch" >&2
    exit 1
fi

app="build/DAWPresence.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
temporary_dir="$(mktemp -d)"
trap 'rm -rf "$temporary_dir"' EXIT

for architecture in arm64 x86_64; do
    swiftc -O -target "${architecture}-apple-macos11.0" main.swift -o "$temporary_dir/DAWPresence-$architecture"
done
lipo -create "$temporary_dir/DAWPresence-arm64" "$temporary_dir/DAWPresence-x86_64" -output "$app/Contents/MacOS/DAWPresence"

# Compile the editable Icon Composer document into the macOS asset catalog and
# an ICNS fallback for older versions of macOS.
xcrun actool "$PWD/DAWPresence.icon" \
    --compile "$PWD/$app/Contents/Resources" \
    --output-format human-readable-text \
    --output-partial-info-plist "$temporary_dir/icon-info.plist" \
    --app-icon DAWPresence --include-all-app-icons \
    --enable-on-demand-resources NO --development-region en \
    --target-device mac --minimum-deployment-target 11.0 --platform macosx

cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIconName</key><string>DAWPresence</string>
<key>CFBundleIconFile</key><string>DAWPresence</string>
<key>CFBundleExecutable</key><string>DAWPresence</string>
<key>CFBundleIdentifier</key><string>com.github.reomgit.dawpresence</string>
<key>CFBundleName</key><string>DAWPresence</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>$version</string>
<key>LSMinimumSystemVersion</key><string>11.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
echo "Built $app ($version)"
