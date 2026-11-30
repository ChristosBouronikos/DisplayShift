#!/usr/bin/env bash
#
# Builds DisplayShift in Debug and Release configurations.
#
# The app is signed ad-hoc (CODE_SIGN_IDENTITY="-"), which is suitable for
# running it on this Mac only. Sharing it with others requires Developer ID
# signing and notarization — see README.md.
#
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

PROJECT="DisplayShift.xcodeproj"
DERIVED="$ROOT/build"

# --- Tool checks ------------------------------------------------------------

if ! command -v xcodegen >/dev/null 2>&1; then
    echo "error: xcodegen not found. Install it with: brew install xcodegen" >&2
    exit 1
fi

if ! command -v xcodebuild >/dev/null 2>&1; then
    echo "error: xcodebuild not found. Install Xcode and select it with xcode-select." >&2
    exit 1
fi

# --- Generate the project when needed ---------------------------------------

if [ ! -d "$PROJECT" ] || [ project.yml -nt "$PROJECT/project.pbxproj" ]; then
    echo "==> Generating $PROJECT from project.yml"
    xcodegen generate
else
    echo "==> $PROJECT is up to date"
fi

# --- Build ------------------------------------------------------------------

for config in Debug Release; do
    echo "==> Building $config"
    xcodebuild \
        -project "$PROJECT" \
        -scheme DisplayShift \
        -configuration "$config" \
        -derivedDataPath "$DERIVED" \
        -quiet \
        build \
        CODE_SIGN_IDENTITY="-" \
        CODE_SIGN_STYLE=Manual \
        DEVELOPMENT_TEAM=""

    APP="$DERIVED/Build/Products/$config/DisplayShift.app"
    if [ ! -d "$APP" ]; then
        echo "error: build succeeded but $APP was not found" >&2
        exit 1
    fi
    echo "    artifact: $APP"
done

# --- Summary ----------------------------------------------------------------

echo
echo "Build complete."
echo "  Debug:   $DERIVED/Build/Products/Debug/DisplayShift.app"
echo "  Release: $DERIVED/Build/Products/Release/DisplayShift.app"
echo
echo "Run the Release build with:"
echo "  open \"$DERIVED/Build/Products/Release/DisplayShift.app\""
echo
echo "These builds are ad-hoc signed and intended for local use."
