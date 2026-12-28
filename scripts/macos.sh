#!/usr/bin/env bash

# ============================================================
# SuperTunnel macOS Development & Build Script
#
# Usage:
#   ./scripts/macos.sh setup
#   ./scripts/macos.sh check
#   ./scripts/macos.sh run
#   ./scripts/macos.sh build
#   ./scripts/macos.sh rebuild
#   ./scripts/macos.sh clean
#   ./scripts/macos.sh open
#   ./scripts/macos.sh xcode
#   ./scripts/macos.sh signing
#   ./scripts/macos.sh info
# ============================================================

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

MACOS_DIR="$PROJECT_ROOT/macos"

BUILD_DIR="$PROJECT_ROOT/build/macos/Build/Products/Release"

DIST_DIR="$PROJECT_ROOT/dist/macos"

APP_SOURCE="$BUILD_DIR/$APP_NAME.app"

APP_DESTINATION="$DIST_DIR/$APP_NAME.app"

WORKSPACE="$MACOS_DIR/Runner.xcworkspace"

ACTION="${1:-build}"

if [[ $# -gt 0 ]]; then
    shift
fi

cd "$PROJECT_ROOT"

# ============================================================
# OUTPUT FUNCTIONS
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
# VALIDATION
# ============================================================

validate_platform() {

    [[ "$(uname -s)" == "Darwin" ]] ||
        error "This script requires macOS."

}

validate_project() {

    [[ -f "$PROJECT_ROOT/pubspec.yaml" ]] ||
        error "pubspec.yaml not found in $PROJECT_ROOT"

    [[ -f "$PROJECT_ROOT/lib/main.dart" ]] ||
        error "lib/main.dart not found."

    [[ -d "$MACOS_DIR" ]] ||
        error "macOS project directory not found."

}

validate_tools() {

    for TOOL in \
        flutter \
        dart \
        xcodebuild \
        xcrun \
        codesign \
        ditto
    do

        command -v "$TOOL" >/dev/null 2>&1 ||
            error "Required command unavailable: $TOOL"

    done

    xcodebuild -version >/dev/null ||
        error "Xcode is not configured correctly."

    xcrun --sdk macosx --show-sdk-path >/dev/null ||
        error "macOS SDK unavailable."

}

# ============================================================
# APPLICATION VERSION
# ============================================================

get_version() {

    awk '/^version:/ {
        print $2
        exit
    }' "$PROJECT_ROOT/pubspec.yaml"

}

# ============================================================
# ENVIRONMENT INFORMATION
# ============================================================

show_info() {

    section "SuperTunnel macOS Environment"

    echo "Application : $APP_NAME"
    echo "Version     : $(get_version)"
    echo "Project     : $PROJECT_ROOT"
    echo "Build       : $BUILD_DIR"
    echo "Output      : $DIST_DIR"
    echo "System      : $(sw_vers -productVersion)"
    echo "Architecture: $(uname -m)"

    echo

    info "Flutter"

    flutter --version

    echo

    info "Dart"

    dart --version

    echo

    info "Xcode"

    xcodebuild -version

    echo

    info "macOS SDK"

    xcrun --sdk macosx --show-sdk-version

    echo

    if command -v pod >/dev/null 2>&1; then

        info "CocoaPods"

        pod --version

    fi

    echo

    info "Available Flutter devices"

    flutter devices

}

# ============================================================
# SETUP
# ============================================================

setup_environment() {

    section "Preparing macOS Development Environment"

    validate_tools

    info "Enabling macOS desktop support..."

    flutter config --enable-macos-desktop

    info "Downloading macOS Flutter SDK artifacts..."

    flutter precache --macos

    info "Installing Flutter dependencies..."

    flutter pub get

    info "Checking Flutter environment..."

    flutter doctor -v

    if [[ -f "$MACOS_DIR/Podfile" ]]; then

        if command -v pod >/dev/null 2>&1; then

            info "Installing CocoaPods dependencies..."

            (
                cd "$MACOS_DIR"
                pod install
            )

        else

            warning "CocoaPods is unavailable."

            warning "Install CocoaPods if required by your Flutter plugins."

        fi

    fi

    echo

    success "macOS development environment prepared."

    echo

    info "Configure signing in Xcode before building."

    echo
    echo "Required capabilities:"
    echo "  - Personal VPN"
    echo "  - Keychain Sharing"
    echo "  - App Sandbox"
    echo "  - Outgoing Network Connections"
    echo
    echo "Open Xcode using:"
    echo "  ./scripts/macos.sh xcode"
    echo

}

# ============================================================
# PROJECT CHECK
# ============================================================

check_project() {

    section "Checking macOS Project"

    validate_tools

    info "Checking dependencies..."

    flutter pub get

    info "Analyzing Dart source..."

    flutter analyze lib

    info "Checking native VPN integration..."

    [[ -f "$MACOS_DIR/Runner/MainFlutterWindow.swift" ]] ||
        error "MainFlutterWindow.swift not found."

    [[ -f "$PROJECT_ROOT/lib/services/macos_vpn_service.dart" ]] ||
        error "macos_vpn_service.dart not found."

    [[ -f "$PROJECT_ROOT/lib/services/vpn_service_factory.dart" ]] ||
        error "vpn_service_factory.dart not found."

    for FILE in \
        "$MACOS_DIR/Runner/DebugProfile.entitlements" \
        "$MACOS_DIR/Runner/Release.entitlements"
    do

        [[ -f "$FILE" ]] ||
            error "Missing entitlements file: $FILE"

        plutil -lint "$FILE"

        /usr/libexec/PlistBuddy \
            -c "Print :com.apple.security.network.client" \
            "$FILE" |
            grep -q 'true' ||
            error "Outgoing network permission missing in $FILE"

        /usr/libexec/PlistBuddy \
            -c "Print :keychain-access-groups" \
            "$FILE" >/dev/null ||
            error "Keychain access group missing in $FILE"

    done

    success "Project checks passed."

}

# ============================================================
# SIGNING INFORMATION
# ============================================================

show_signing() {

    section "macOS Signing Information"

    info "Available code signing identities..."

    security find-identity \
        -v \
        -p codesigning

    echo

    info "Xcode signing configuration..."

    xcodebuild \
        -workspace "$WORKSPACE" \
        -scheme Runner \
        -configuration Release \
        -showBuildSettings |
        grep -E \
        'PRODUCT_BUNDLE_IDENTIFIER|DEVELOPMENT_TEAM|CODE_SIGN_STYLE|CODE_SIGN_IDENTITY|CODE_SIGN_ENTITLEMENTS|MACOSX_DEPLOYMENT_TARGET' ||
        true

    if [[ -d "$APP_DESTINATION" ]]; then

        echo

        info "Exported application signature..."

        codesign \
            -dv \
            --verbose=4 \
            "$APP_DESTINATION" 2>&1

        echo

        info "Exported application entitlements..."

        codesign \
            -d \
            --entitlements :- \
            "$APP_DESTINATION"

    fi

}

# ============================================================
# RUN DEBUG APPLICATION
# ============================================================

run_debug() {

    section "Running SuperTunnel macOS"

    validate_tools

    flutter pub get

    flutter run -d macos "$@"

}

# ============================================================
# CLEAN
# ============================================================

clean_project() {

    section "Cleaning Flutter Build"

    validate_tools

    flutter clean

    success "Flutter build cleaned."

    info "Existing dist directory preserved."

}

# ============================================================
# VERIFY RELEASE APPLICATION
# ============================================================

verify_release() {

    section "Verifying macOS Application"

    [[ -d "$APP_SOURCE" ]] ||
        error "Application bundle not found: $APP_SOURCE"

    info "Checking application signature..."

    codesign \
        --verify \
        --deep \
        --strict \
        --verbose=2 \
        "$APP_SOURCE"

    local ENTITLEMENTS

    ENTITLEMENTS=$(
        codesign \
            -d \
            --entitlements :- \
            "$APP_SOURCE" 2>/dev/null
    )

    printf '%s\n' "$ENTITLEMENTS" |
        grep -q 'keychain-access-groups' ||
        error "Signed application lacks Keychain Sharing entitlement."

    info "Application executable architectures..."

    local EXECUTABLE

    EXECUTABLE=$(
        /usr/libexec/PlistBuddy \
            -c "Print :CFBundleExecutable" \
            "$APP_SOURCE/Contents/Info.plist"
    )

    lipo -archs \
        "$APP_SOURCE/Contents/MacOS/$EXECUTABLE"

    echo

    info "Application bundle size..."

    du -sh "$APP_SOURCE"

    success "Application signature and entitlements checked."

}

# ============================================================
# EXPORT RELEASE
# ============================================================

export_release() {

    section "Exporting macOS Application"

    mkdir -p "$DIST_DIR"

    local STAGING_DIR
    local BACKUP

    STAGING_DIR=$(
        mktemp -d "$DIST_DIR/.build.XXXXXXXX"
    )

    BACKUP=""

    info "Copying application bundle..."

    if ! ditto \
        "$APP_SOURCE" \
        "$STAGING_DIR/$APP_NAME.app"
    then

        rm -rf -- "$STAGING_DIR"

        error "Failed to copy application bundle."

    fi

    if [[ -d "$APP_DESTINATION" ]]; then

        BACKUP="$DIST_DIR/$APP_NAME-$(date +%Y%m%d-%H%M%S)-$$.app"

        mv "$APP_DESTINATION" "$BACKUP"

        info "Previous application saved to $BACKUP"

    fi

    if ! mv \
        "$STAGING_DIR/$APP_NAME.app" \
        "$APP_DESTINATION"
    then

        if [[ -n "$BACKUP" && -d "$BACKUP" ]]; then
            mv "$BACKUP" "$APP_DESTINATION"
        fi

        rm -rf -- "$STAGING_DIR"

        error "Application export failed."

    fi

    rmdir "$STAGING_DIR"

    success "Application exported successfully."

}

# ============================================================
# BUILD RELEASE
# ============================================================

build_release() {

    section "Building SuperTunnel macOS Release"

    check_project

    info "Building release application..."

    flutter build macos --release

    verify_release

    export_release

    echo
    echo "================================================"
    echo " SuperTunnel macOS Build Complete"
    echo "================================================"
    echo
    echo "Version      : $(get_version)"
    echo "Application  : $APP_DESTINATION"
    echo "Architecture : $(uname -m)"
    echo

    du -sh "$APP_DESTINATION"

    echo

    success "Release build completed."

}

# ============================================================
# OPEN RELEASE
# ============================================================

open_release() {

    [[ -d "$APP_DESTINATION" ]] ||
        error "Release application missing. Run ./scripts/macos.sh build"

    info "Launching $APP_NAME..."

    open "$APP_DESTINATION"

}

# ============================================================
# OPEN XCODE
# ============================================================

open_xcode() {

    [[ -d "$WORKSPACE" ]] ||
        error "Xcode workspace not found: $WORKSPACE"

    info "Opening Xcode..."

    open "$WORKSPACE"

}

# ============================================================
# HELP
# ============================================================

show_help() {

    echo
    echo "SuperTunnel macOS commands"
    echo
    echo "  ./scripts/macos.sh setup"
    echo "  ./scripts/macos.sh check"
    echo "  ./scripts/macos.sh run"
    echo "  ./scripts/macos.sh build"
    echo "  ./scripts/macos.sh rebuild"
    echo "  ./scripts/macos.sh clean"
    echo "  ./scripts/macos.sh open"
    echo "  ./scripts/macos.sh xcode"
    echo "  ./scripts/macos.sh signing"
    echo "  ./scripts/macos.sh info"
    echo

}

# ============================================================
# MAIN
# ============================================================

validate_platform

validate_project

echo
echo "================================================"
echo " SuperTunnel macOS"
echo "================================================"
echo
echo "Version      : $(get_version)"
echo "Project      : $PROJECT_ROOT"
echo "Platform     : macOS"
echo "Architecture : $(uname -m)"
echo "Action       : $ACTION"
echo

case "$ACTION" in

    setup)
        setup_environment
        ;;

    check)
        check_project
        ;;

    run)
        run_debug "$@"
        ;;

    build)
        build_release
        ;;

    rebuild)
        clean_project
        build_release
        ;;

    clean)
        clean_project
        ;;

    open)
        open_release
        ;;

    xcode)
        open_xcode
        ;;

    signing)
        show_signing
        ;;

    info)
        show_info
        ;;

    help|--help|-h)
        show_help
        ;;

    *)
        show_help
        exit 1
        ;;

esac