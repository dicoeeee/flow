#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

tag=${1:-}
if [[ ! "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "Usage: bash scripts/package-release.sh vX.Y.Z" >&2
    exit 1
fi
version=${tag#v}

FLOW_VERSION="$version" FLOW_SIGN_AD_HOC=1 ./scripts/build-app.sh
bundle=build/Flow.app
plist=$bundle/Contents/Info.plist
plutil -lint "$plist"
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist")" = "$version"
test "$(lipo -archs "$bundle/Contents/MacOS/Flow")" = arm64
cmp Resources/AppIcon.icns "$bundle/Contents/Resources/AppIcon.icns"
codesign --verify --deep --strict --verbose=2 "$bundle"

out="build/releases/$tag"
zip="Flow-$version-macOS-arm64.zip"
mkdir -p "$out"
ditto -c -k --sequesterRsrc --keepParent "$bundle" "$out/$zip"
(
    cd "$out"
    unzip -tq "$zip"
    shasum -a 256 "$zip" > "$zip.sha256"
)
printf 'Packaged %s/%s\n' "$out" "$zip"
