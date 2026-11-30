#!/usr/bin/env bash
#
# Packages a Release build of DisplayShift for local use.
#
# The resulting app is ad-hoc signed (codesign --sign -). It runs on this Mac,
# but Gatekeeper warns other people and may refuse to open it after download.
#
# Distributing to others requires a Developer ID Application certificate,
# hardened runtime, notarization, and stapling — see DEVELOPMENT.md
# ("Code signing and notarization"). Never disable Gatekeeper as a workaround.
#
# Usage:
#   Scripts/package.sh          # build and package the .app
#   Scripts/package.sh --dmg    # also create build/DisplayShift-<version>.dmg
#
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

PROJECT="DisplayShift.xcodeproj"
DERIVED="$ROOT/build"
PACKAGE_DIR="$DERIVED/package"
PACKAGED_APP="$PACKAGE_DIR/DisplayShift.app"

MAKE_DMG=0
for arg in "$@"; do
    case "$arg" in
        --dmg)
            MAKE_DMG=1
            ;;
        -h|--help)
            sed -n '2,15p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
            exit 0
            ;;
        *)
            echo "error: unknown option: $arg (try --help)" >&2
            exit 1
            ;;
    esac
done

# --- Tool checks ------------------------------------------------------------

if ! command -v xcodebuild >/dev/null 2>&1; then
    echo "error: xcodebuild not found. Install Xcode and select it with xcode-select." >&2
    exit 1
fi

# --- Generate the project when needed ---------------------------------------

if [ ! -d "$PROJECT" ] || [ project.yml -nt "$PROJECT/project.pbxproj" ]; then
    if ! command -v xcodegen >/dev/null 2>&1; then
        echo "error: $PROJECT is missing or stale and xcodegen is not installed." >&2
        echo "       Install it with: brew install xcodegen" >&2
        exit 1
    fi
    echo "==> Generating $PROJECT from project.yml"
    xcodegen generate
fi

# --- Build Release ----------------------------------------------------------

echo "==> Building Release"
xcodebuild \
    -project "$PROJECT" \
    -scheme DisplayShift \
    -configuration Release \
    -derivedDataPath "$DERIVED" \
    -quiet \
    build \
    CODE_SIGN_IDENTITY="-" \
    CODE_SIGN_STYLE=Manual \
    DEVELOPMENT_TEAM=""

BUILT_APP="$DERIVED/Build/Products/Release/DisplayShift.app"
if [ ! -d "$BUILT_APP" ] && [ -d "$DERIVED/Release/DisplayShift.app" ]; then
    # Older/alternate build layouts place products directly under SYMROOT.
    BUILT_APP="$DERIVED/Release/DisplayShift.app"
fi
if [ ! -d "$BUILT_APP" ]; then
    echo "error: Release build product not found under $DERIVED" >&2
    exit 1
fi
echo "    built: $BUILT_APP"

# --- Copy into the package directory ----------------------------------------

echo "==> Preparing $PACKAGE_DIR"
rm -rf "$PACKAGE_DIR"
mkdir -p "$PACKAGE_DIR"
ditto "$BUILT_APP" "$PACKAGED_APP"
echo "    copied: $PACKAGED_APP"

# --- Re-sign ad-hoc and verify ----------------------------------------------

echo "==> Re-signing ad-hoc (local use only)"
codesign --force --deep --sign - "$PACKAGED_APP"
codesign --verify --deep --strict --verbose=2 "$PACKAGED_APP"
echo "    signature verified"

# --- Read version from the packaged app -------------------------------------

VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" \
    "$PACKAGED_APP/Contents/Info.plist" 2>/dev/null || true)"
if [ -z "$VERSION" ]; then
    echo "error: could not read CFBundleShortVersionString from the packaged app" >&2
    exit 1
fi

# --- Optional DMG -----------------------------------------------------------

if [ "$MAKE_DMG" -eq 1 ]; then
    DMG="$DERIVED/DisplayShift-$VERSION.dmg"
    echo "==> Creating $DMG"
    hdiutil create \
        -volname DisplayShift \
        -srcfolder "$PACKAGED_APP" \
        -ov \
        -format UDZO \
        "$DMG"
    echo "    created: $DMG"
fi

# --- Summary ----------------------------------------------------------------

echo
echo "Package complete (version $VERSION)."
echo "  App: $PACKAGED_APP"
if [ "$MAKE_DMG" -eq 1 ]; then
    echo "  DMG: $DERIVED/DisplayShift-$VERSION.dmg"
fi
echo
echo "This artifact is ad-hoc signed: for personal use on this Mac."
echo "Sharing it requires Developer ID signing, notarization, and stapling."
