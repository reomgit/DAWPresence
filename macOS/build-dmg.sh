#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

./build.sh
staging_dir="$(mktemp -d)"
trap 'rm -rf "$staging_dir"' EXIT

ditto "build/DAWPresence.app" "$staging_dir/DAWPresence.app"
ln -s /Applications "$staging_dir/Applications"
dmg="build/DAWPresence-macOS.dmg"
rm -f "$dmg"
hdiutil create -quiet -volname "DAWPresence" -srcfolder "$staging_dir" -format UDZO "$dmg"
hdiutil verify -quiet "$dmg"
echo "Built $dmg"
