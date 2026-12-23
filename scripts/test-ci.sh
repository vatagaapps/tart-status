#!/bin/bash
# No actual Tart VM, account, network access or signing certificate is needed.
set -euo pipefail
cd "$(dirname "$0")/.."
test "$(uname -s)" = Darwin
test "$(uname -m)" = arm64
work="$(mktemp -d "${TMPDIR:-/tmp}/tartstatus-ci.XXXXXX")"
trap 'rm -rf "$work"' EXIT
# Copy source files away from shared-folder timestamps and isolate generated output.
for item in Sources Shared Widget Tests Resources LICENSE project.yml DeveloperDefaults.xcconfig VERSION; do
    ditto "$item" "$work/$item"
done
source scripts/version-env.sh
cd "$work"
flags=(-target arm64-apple-macosx14.0 -swift-version 5)
xcrun swiftc -typecheck "${flags[@]}" -D TART_HOST Sources/*.swift Shared/*.swift
xcrun swiftc -typecheck "${flags[@]}" Widget/*.swift Shared/*.swift

# Standalone test executables share the production sources. Suppress only the
# application entry point in a temporary copy; the repository stays untouched.
sed '/^@main$/d' Sources/TartStatus.swift > "$work/TestApp.swift"
sources=("$work/TestApp.swift")
for source in Sources/*.swift; do
    [[ "$source" == Sources/TartStatus.swift ]] || sources+=("$source")
done
count=0
for test in Tests/*Tests.swift; do
    name="$(basename "$test" .swift)"
    echo "== $name =="
    xcrun swiftc "${flags[@]}" -D TART_HOST "${sources[@]}" Shared/*.swift "$test" -o "$work/$name"
    "$work/$name"
    count=$((count+1))
done
[[ "$count" -gt 0 ]]
echo "PASS: $count test suites"

if [[ "${1:-}" == --build ]]; then
    xcodegen generate
    xcodebuild -project TartStatus.xcodeproj -scheme TartStatus \
        -configuration Release -destination 'platform=macOS,arch=arm64' \
        -derivedDataPath "$work/build" CODE_SIGNING_ALLOWED=NO \
        TART_LOCAL_SNAPSHOT=NO MARKETING_VERSION="$BASE_VERSION" \
        CURRENT_PROJECT_VERSION="$APPLE_BUILD" TART_RELEASE_VERSION="$RELEASE_VERSION" \
        build > "$work/build.log" 2>&1 || { tail -100 "$work/build.log"; exit 1; }
    app="$work/build/Build/Products/Release/TartStatus.app"
    widget="$app/Contents/PlugIns/TartStatusWidget.appex"
    test -d "$app" && test -d "$widget"
    lipo "$app/Contents/MacOS/TartStatus" -verify_arch arm64
    lipo "$widget/Contents/MacOS/TartStatusWidget" -verify_arch arm64
    echo "PASS: unsigned arm64 Release app and widget"
fi
