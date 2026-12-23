#!/bin/bash
# Source from the root of the repository.
RELEASE_VERSION="$(tr -d '\r\n' < VERSION)"
if [[ ! "$RELEASE_VERSION" =~ ^([0-9]+[.][0-9]+[.][0-9]+)(-(alpha|beta|rc)[.]([1-9][0-9]*))?$ ]]; then
    echo "Некорректная версия: $RELEASE_VERSION" >&2
    exit 1
fi
BASE_VERSION="${BASH_REMATCH[1]}"
phase="${BASH_REMATCH[3]:-stable}"
counter="${BASH_REMATCH[4]:-1}"
case "$phase" in
    alpha) phase_number=1 ;;
    beta) phase_number=2 ;;
    rc) phase_number=3 ;;
    stable) phase_number=4 ;;
esac
APPLE_BUILD="$phase_number.$counter"
RELEASE_TAG="v$RELEASE_VERSION"
