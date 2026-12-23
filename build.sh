#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
source scripts/version-env.sh
signing=("MARKETING_VERSION=$BASE_VERSION")
if [[ -n "${DEVELOPMENT_TEAM:-}" ]]; then
    : "${TART_PREFIX:?Set a unique reverse-DNS TART_PREFIX}"
    signing+=("DEVELOPMENT_TEAM=$DEVELOPMENT_TEAM" "TART_PREFIX=$TART_PREFIX")
elif [[ ! -f Developer.xcconfig ]]; then
    echo "Copy Developer.xcconfig.template to Developer.xcconfig and set your Team ID and unique prefix." >&2
    exit 1
fi
xcodegen generate
xcodebuild -project TartStatus.xcodeproj -scheme TartStatus \
    -configuration Release -destination 'platform=macOS,arch=arm64' \
    -derivedDataPath "$PWD/build" \
    "${signing[@]}" CURRENT_PROJECT_VERSION="$APPLE_BUILD" TART_RELEASE_VERSION="$RELEASE_VERSION" build
