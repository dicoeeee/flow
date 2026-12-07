#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

version=${FLOW_VERSION:-1.0}
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ ]]; then
    echo "Invalid FLOW_VERSION: $version (expected X.Y or X.Y.Z)" >&2
    exit 1
fi

swift build -c release
bin_path=$(swift build -c release --show-bin-path)
bundle=build/Flow.app
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
install -m 644 Resources/AppIcon.icns "$bundle/Contents/Resources/AppIcon.icns"
install -m 755 "$bin_path/Flow" "$bundle/Contents/MacOS/Flow"
cat > "$bundle/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>com.flow.pomodoro</string>
    <key>CFBundleName</key><string>Flow</string>
    <key>CFBundleDisplayName</key><string>Flow</string>
    <key>CFBundleExecutable</key><string>Flow</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSRemindersFullAccessUsageDescription</key><string>macOS 仅提供提醒事项的完整访问权限入口；Flow 严格仅以只读方式读取你的高优先级提醒事项作为专注目标，绝不修改、勾选或删除任何内容。</string>
    <key>NSRemindersUsageDescription</key><string>macOS 仅提供提醒事项的完整访问权限入口；Flow 严格仅以只读方式读取你的高优先级提醒事项作为专注目标，绝不修改、勾选或删除任何内容。</string>
</dict>
</plist>
PLIST
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $version" "$bundle/Contents/Info.plist"
identity=
if [[ "${FLOW_SIGN_AD_HOC:-0}" != 1 ]]; then
    identity=$(security find-identity -v -p codesigning | awk '/"Apple Development:/ && !found { print $2; found=1 }')
fi
if [[ -n "$identity" ]]; then
    echo "Signing with Apple Development"
else
    identity=-
    echo "Signing ad hoc"
fi
codesign --force --deep --sign "$identity" "$bundle"
touch "$bundle"
echo "Packaged $bundle"
