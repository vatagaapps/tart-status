#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
source scripts/version-env.sh
out="${1:-$(cd ../.. && pwd)/builds/TartStatus-$RELEASE_TAG-macos-arm64}"
[[ ! -e "$out" ]] || { echo "Папка сборки уже существует; укажите новую." >&2; exit 1; }
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
work="$(mktemp -d "${TMPDIR:-/tmp}/tartstatus-local.XXXXXX")"
echo "Временная папка: $work"
for item in Sources Shared Widget Resources LICENSE project.yml DeveloperDefaults.xcconfig; do ditto "$item" "$work/$item"; done
cd "$work"
xcodegen generate
xcodebuild -project TartStatus.xcodeproj -scheme TartStatus \
    -configuration Release -destination 'platform=macOS,arch=arm64' \
    -derivedDataPath "$work/build" CODE_SIGNING_ALLOWED=NO TART_LOCAL_SNAPSHOT=YES \
    TART_PREFIX=local.tartstatus.dev MARKETING_VERSION="$BASE_VERSION" CURRENT_PROJECT_VERSION="$APPLE_BUILD" TART_RELEASE_VERSION="$RELEASE_VERSION" build > "$work/build.log" 2>&1 || { tail -100 "$work/build.log"; exit 1; }
app="$work/build/Build/Products/Release/TartStatus.app"
widget="$app/Contents/PlugIns/TartStatusWidget.appex"
# Local test only, no restricted App Group entitlement and no notarization.
# The widget stays sandboxed; only the application's status and command directories are permitted.
cat > "$work/widget-local.entitlements" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>com.apple.security.app-sandbox</key><true/>
<key>com.apple.security.temporary-exception.files.home-relative-path.read-only</key>
<array><string>/Library/Application Support/TartStatusLocal/</string></array>
<key>com.apple.security.temporary-exception.files.home-relative-path.read-write</key>
<array><string>/Library/Application Support/TartStatusLocal/Requests/</string></array>
</dict></plist>
EOF
codesign --force --sign - --timestamp=none --entitlements "$work/widget-local.entitlements" "$widget"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --deep --strict "$app"
mkdir -p "$out"
ditto "$app" "$out/TartStatus.app"
codesign --verify --deep --strict "$out/TartStatus.app"
echo "Готово: $out/TartStatus.app"
