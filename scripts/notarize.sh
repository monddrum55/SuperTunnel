#!/usr/bin/env bash

# ============================================================
# SuperTunnel macOS Notarization
#
# Usage:
#   ./scripts/notarize.sh
# ============================================================

set +x
set -Eeuo pipefail

# ============================================================
# PROJECT PATHS
# ============================================================

SCRIPT_DIR="$(
    cd "$(dirname "${BASH_SOURCE[0]}")"
    pwd
)"

PROJECT_ROOT="$(
    cd "$SCRIPT_DIR/.."
    pwd
)"

APP_NAME="SuperTunnel"

DIST_DIR="$PROJECT_ROOT/dist/macos"

APP_PATH="$DIST_DIR/$APP_NAME.app"

ZIP_NAME="SuperTunnel-signed.zip"

ZIP_PATH="$DIST_DIR/$ZIP_NAME"

WORKFLOW="notarize-macos.yml"

cd "$PROJECT_ROOT"

# ============================================================
# OUTPUT
# ============================================================

info() {
    printf '\033[1;34m[INFO]\033[0m %s\n' "$*"
}

success() {
    printf '\033[1;32m[OK]\033[0m %s\n' "$*"
}

warning() {
    printf '\033[1;33m[WARN]\033[0m %s\n' "$*"
}

error() {
    printf '\033[1;31m[ERROR]\033[0m %s\n' "$*" >&2
    exit 1
}

section() {
    echo
    echo "================================================"
    echo " $*"
    echo "================================================"
    echo
}

# ============================================================
# ENVIRONMENT VALIDATION
# ============================================================

section "Checking Local Environment"

[[ "$(uname -s)" == "Darwin" ]] ||
    error "macOS is required."

for COMMAND in \
    gh \
    git \
    codesign \
    ditto \
    shasum \
    plutil
do

    command -v "$COMMAND" >/dev/null 2>&1 ||
        error "Missing command: $COMMAND"

done

gh auth status >/dev/null 2>&1 ||
    error "Authenticate using: gh auth login"

REPOSITORY=$(
    gh repo view \
        --json nameWithOwner \
        --jq '.nameWithOwner'
)

[[ -n "$REPOSITORY" ]] ||
    error "Unable to identify GitHub repository."

DEFAULT_BRANCH=$(
    gh repo view \
        --json defaultBranchRef \
        --jq '.defaultBranchRef.name'
)

echo "Repository : $REPOSITORY"
echo "Branch     : $DEFAULT_BRANCH"

# ============================================================
# APPLICATION VALIDATION
# ============================================================

section "Checking SuperTunnel Application"

[[ -d "$APP_PATH" ]] ||
    error "Application missing: $APP_PATH"

PLIST="$APP_PATH/Contents/Info.plist"

[[ -f "$PLIST" ]] ||
    error "Info.plist missing."

VERSION=$(
    /usr/libexec/PlistBuddy \
        -c "Print :CFBundleShortVersionString" \
        "$PLIST"
)

BUILD=$(
    /usr/libexec/PlistBuddy \
        -c "Print :CFBundleVersion" \
        "$PLIST"
)

BUNDLE_ID=$(
    /usr/libexec/PlistBuddy \
        -c "Print :CFBundleIdentifier" \
        "$PLIST"
)

echo "Application : $APP_NAME"
echo "Version     : $VERSION"
echo "Build       : $BUILD"
echo "Bundle ID   : $BUNDLE_ID"
echo "Path        : $APP_PATH"

[[ "$BUNDLE_ID" == "net.supertunnel.client" ]] ||
    error "Unexpected bundle identifier."

[[ "$VERSION" =~ ^[a-zA-Z0-9._+-]+$ ]] ||
    error "Invalid version."

[[ "$BUILD" =~ ^[a-zA-Z0-9._+-]+$ ]] ||
    error "Invalid build number."

# ============================================================
# CODE SIGNATURE
# ============================================================

section "Checking Developer ID Signature"

codesign \
    --verify \
    --deep \
    --strict \
    --verbose=4 \
    "$APP_PATH"

SIGNATURE=$(
    codesign -dv --verbose=4 "$APP_PATH" 2>&1
)

printf '%s\n' "$SIGNATURE"

grep -q '^Authority=Developer ID Application:' \
    <<< "$SIGNATURE" ||
    error "Developer ID Application certificate required."

grep -Eq 'flags=.*runtime' \
    <<< "$SIGNATURE" ||
    error "Hardened Runtime must be enabled."

grep -q '^Timestamp=' \
    <<< "$SIGNATURE" ||
    error "Secure timestamp missing."

success "Application signature verified."

# ============================================================
# PACKAGE APPLICATION
# ============================================================

section "Creating Notarization Package"

TEMP_DIR=$(mktemp -d)

cleanup() {
    rm -rf -- "$TEMP_DIR"
}

trap cleanup EXIT

ditto \
    -c \
    -k \
    --sequesterRsrc \
    --keepParent \
    "$APP_PATH" \
    "$TEMP_DIR/$ZIP_NAME"

mv -f "$TEMP_DIR/$ZIP_NAME" "$ZIP_PATH"

SHA256=$(
    shasum -a 256 "$ZIP_PATH" |
    awk '{print $1}'
)

echo "ZIP    : $ZIP_PATH"
echo "SHA256 : $SHA256"

du -h "$ZIP_PATH"

success "Application packaged."

# ============================================================
# GITHUB DRAFT RELEASE
# ============================================================

section "Uploading Signed Application"

TIMESTAMP=$(date -u +%Y%m%d-%H%M%S)

RELEASE_TAG="notarize-${VERSION}-${BUILD}-${TIMESTAMP}"

echo "Draft release: $RELEASE_TAG"

gh release create "$RELEASE_TAG" \
    "$ZIP_PATH" \
    --repo "$REPOSITORY" \
    --draft \
    --target "$DEFAULT_BRANCH" \
    --title "SuperTunnel $VERSION ($BUILD) Notarization" \
    --notes "Temporary signed application for Apple notarization."

success "Signed application uploaded."

# ============================================================
# TRIGGER WORKFLOW
# ============================================================

section "Starting GitHub Notarization"

gh workflow run "$WORKFLOW" \
    --repo "$REPOSITORY" \
    --ref "$DEFAULT_BRANCH" \
    -f release_tag="$RELEASE_TAG" \
    -f sha256="$SHA256"

success "Notarization workflow triggered."

# ============================================================
# SUMMARY
# ============================================================

echo
echo "================================================"
echo " SuperTunnel Notarization Started"
echo "================================================"
echo

echo "Application : $APP_NAME"
echo "Version     : $VERSION"
echo "Build       : $BUILD"
echo "Repository  : $REPOSITORY"
echo "Release     : $RELEASE_TAG"

echo

echo "Monitor workflow:"

echo "https://github.com/$REPOSITORY/actions/workflows/$WORKFLOW"

echo

echo "After successful notarization, download:"

echo "  SuperTunnel-macOS.zip"
echo "  SuperTunnel-macOS.zip.sha256"

echo