#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
fixture="$(mktemp -d)"
trap 'rm -rf -- "$fixture"' EXIT
export SUPERHOUND_APPLICATIONS_DIR="$fixture/Applications" HOME="$fixture/home"
scripts/install.sh .build/Superhound.app
[[ -x "$SUPERHOUND_APPLICATIONS_DIR/Superhound.app/Contents/MacOS/Superhound" ]]
scripts/install.sh .build/Superhound.app
find "$SUPERHOUND_APPLICATIONS_DIR" -path '*/previous.app/Contents/Info.plist' | read -r backup
ditto .build/Superhound.app "$fixture/quarantined.app"
xattr -w com.apple.quarantine '0083;00000000;Chrome;' "$fixture/quarantined.app"
ditto .build/Superhound.app "$HOME/Applications/Superhound.app"
scripts/install.sh "$fixture/quarantined.app"
if xattr -r "$SUPERHOUND_APPLICATIONS_DIR/Superhound.app" | grep -q com.apple.quarantine; then echo 'FAIL: kept the quarantine flag'; exit 1; fi
[[ ! -e "$HOME/Applications/Superhound.app" ]] || { echo 'FAIL: left the copy in ~/Applications'; exit 1; }
[[ "$(find "$SUPERHOUND_APPLICATIONS_DIR" -path '*/previous.app/Contents/Info.plist' | wc -l)" -eq 3 ]] || { echo 'FAIL: lost a previous bundle'; exit 1; }
mv "$SUPERHOUND_APPLICATIONS_DIR/Superhound.app" "$fixture/valid.app"
mkdir -p "$SUPERHOUND_APPLICATIONS_DIR/Superhound.app/Contents"
cp "$fixture/valid.app/Contents/Info.plist" "$SUPERHOUND_APPLICATIONS_DIR/Superhound.app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c 'Set :CFBundleIdentifier com.example.unrelated' "$SUPERHOUND_APPLICATIONS_DIR/Superhound.app/Contents/Info.plist"
if scripts/install.sh .build/Superhound.app; then echo 'FAIL: replaced unrelated bundle'; exit 1; fi
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$SUPERHOUND_APPLICATIONS_DIR/Superhound.app/Contents/Info.plist")" == com.example.unrelated ]]
rm -rf "$SUPERHOUND_APPLICATIONS_DIR/Superhound.app"
ln -s "$fixture/valid.app" "$SUPERHOUND_APPLICATIONS_DIR/Superhound.app"
if scripts/install.sh .build/Superhound.app; then echo 'FAIL: followed destination symlink'; exit 1; fi
[[ -L "$SUPERHOUND_APPLICATIONS_DIR/Superhound.app" ]]
echo 'PASS installer: install, upgrade backup, quarantine removal, ~/Applications copy moved, unrelated identity and symlink rejection'
