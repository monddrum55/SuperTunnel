#!/usr/bin/env bash

# ============================================================
# SuperTunnel Ubuntu Development & Build Script
#
# Usage:
#   ./scripts/ubuntu.sh setup
#   ./scripts/ubuntu.sh check
#   ./scripts/ubuntu.sh run
#   ./scripts/ubuntu.sh build
#   ./scripts/ubuntu.sh rebuild
#   ./scripts/ubuntu.sh clean
#   ./scripts/ubuntu.sh open
#   ./scripts/ubuntu.sh info
#   ./scripts/ubuntu.sh connect
#   ./scripts/ubuntu.sh disconnect
#   ./scripts/ubuntu.sh status
#   ./scripts/ubuntu.sh logs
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

BINARY_NAME="supertunnel"

DIST_ROOT="$PROJECT_ROOT/dist"

DIST_DIR="$DIST_ROOT/linux"

VPN_NAME="SuperTunnel France"

VPN_HOST="fr01.supertunnel.net"

VPN_EXPECTED_IP="83.136.210.58"

VPN_CA="/etc/ssl/certs/ISRG_Root_X1.pem"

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
# PLATFORM VALIDATION
# ============================================================

[[ "$(uname -s)" == "Linux" ]] ||
    error "This script requires Linux."

[[ -f /etc/os-release ]] ||
    error "Unable to identify operating system."

source /etc/os-release

[[ "$ID" == "ubuntu" ]] ||
    error "Ubuntu is required."

[[ "$EUID" -ne 0 ]] ||
    error "Run this script as your normal desktop user."

case "$(uname -m)" in

    x86_64)
        ARCH="x64"
        ;;

    aarch64|arm64)
        ARCH="arm64"
        ;;

    *)
        error "Unsupported architecture: $(uname -m)"
        ;;

esac

BUILD_DIR="$PROJECT_ROOT/build/linux/$ARCH/release/bundle"

APP_DESTINATION="$DIST_DIR/$BINARY_NAME"

# ============================================================
# PROJECT VALIDATION
# ============================================================

validate_project() {

    [[ -f "$PROJECT_ROOT/pubspec.yaml" ]] ||
        error "pubspec.yaml not found in $PROJECT_ROOT"

    [[ -f "$PROJECT_ROOT/lib/main.dart" ]] ||
        error "lib/main.dart not found."

    [[ -d "$PROJECT_ROOT/linux" ]] ||
        error "Linux project directory not found."

}

validate_flutter() {

    command -v flutter >/dev/null 2>&1 ||
        error "Flutter is not installed."

    command -v dart >/dev/null 2>&1 ||
        error "Dart is not installed."

}

get_version() {

    awk '/^version:/ {
        print $2
        exit
    }' "$PROJECT_ROOT/pubspec.yaml"

}

# ============================================================
# PACKAGE MANAGEMENT
# ============================================================

package_installed() {

    local PACKAGE="$1"

    [[ "$(
        dpkg-query \
            -W \
            -f='${Status}' \
            "$PACKAGE" 2>/dev/null || true
    )" == "install ok installed" ]]

}

install_dependencies() {

    section "Installing Ubuntu Dependencies"

    local PACKAGES=(
        curl
        git
        unzip
        xz-utils
        zip
        clang
        cmake
        ninja-build
        pkg-config
        libglu1-mesa
        libgtk-3-dev
        libstdc++-12-dev
        libsecret-1-0
        libsecret-1-dev
        libx11-dev
        libxi-dev
        gnome-keyring
        network-manager
        network-manager-strongswan
        libcharon-extra-plugins
        ca-certificates
        openssl
        iproute2
        mesa-utils
        file
    )

    local MISSING=()

    for PACKAGE in "${PACKAGES[@]}"; do

        if package_installed "$PACKAGE"; then

            success "$PACKAGE installed."

        else

            MISSING+=("$PACKAGE")

        fi

    done

    if (( ${#MISSING[@]} > 0 )); then

        info "Installing missing packages..."

        sudo apt-get update

        sudo apt-get \
            -o DPkg::Lock::Timeout=300 \
            install -y "${MISSING[@]}"

    else

        success "All dependencies already installed."

    fi

    if [[ ! -s "$VPN_CA" ]]; then

        info "Refreshing trusted certificates..."

        sudo update-ca-certificates

    fi

    [[ -s "$VPN_CA" ]] ||
        error "ISRG Root X1 certificate missing."

    success "Ubuntu dependencies ready."

}

# ============================================================
# FLUTTER ENVIRONMENT
# ============================================================

setup_environment() {

    install_dependencies

    section "Preparing Flutter Environment"

    validate_flutter

    flutter config --enable-linux-desktop

    flutter precache --linux

    flutter pub get

    flutter doctor -v

    success "Ubuntu development environment ready."

}

# ============================================================
# ENVIRONMENT INFORMATION
# ============================================================

show_info() {

    section "SuperTunnel Ubuntu Environment"

    echo "Application : $APP_NAME"
    echo "Version     : $(get_version)"
    echo "Project     : $PROJECT_ROOT"
    echo "Build       : $BUILD_DIR"
    echo "Output      : $DIST_DIR"
    echo "System      : $PRETTY_NAME"
    echo "Architecture: $ARCH"
    echo "Display     : ${XDG_SESSION_TYPE:-unknown}"

    echo

    if command -v flutter >/dev/null 2>&1; then

        info "Flutter"

        flutter --version

        echo

        flutter devices

    fi

    echo

    if command -v nmcli >/dev/null 2>&1; then

        info "NetworkManager"

        nmcli --version

    fi

    echo

    if command -v glxinfo >/dev/null 2>&1; then

        info "Graphics renderer"

        glxinfo -B 2>/dev/null |
            grep -E \
            'OpenGL vendor|OpenGL renderer|OpenGL version' ||
            true

    fi

    echo

    info "Virtualization"

    systemd-detect-virt || true

    echo

}

# ============================================================
# PROJECT CHECK
# ============================================================

check_project() {

    section "Checking Ubuntu Project"

    validate_flutter

    flutter pub get

    flutter analyze lib

    [[ -f "$PROJECT_ROOT/lib/services/linux_vpn_service.dart" ]] ||
        error "linux_vpn_service.dart missing."

    [[ -f "$PROJECT_ROOT/lib/services/vpn_service_factory.dart" ]] ||
        error "vpn_service_factory.dart missing."

    [[ -s "$VPN_CA" ]] ||
        error "Trusted CA certificate missing."

    openssl x509 \
        -in "$VPN_CA" \
        -noout \
        -checkend 0 >/dev/null ||
        error "Trusted CA certificate expired."

    command -v nmcli >/dev/null 2>&1 ||
        error "NetworkManager unavailable."

    systemctl is-active --quiet NetworkManager ||
        error "NetworkManager is not running."

    package_installed network-manager-strongswan ||
        error "NetworkManager strongSwan plugin missing."

    package_installed libsecret-1-dev ||
        error "libsecret development package missing."

    success "Project checks passed."

}

# ============================================================
# SOFTWARE RENDERING
# ============================================================

configure_rendering() {

    # Default to software rendering for the current
    # Ubuntu development environment.
    #
    # Override using:
    #   ST_SOFTWARE_RENDERING=0 ./scripts/ubuntu.sh run

    if [[ "${ST_SOFTWARE_RENDERING:-1}" == "1" ]]; then

        export LIBGL_ALWAYS_SOFTWARE=true

        info "Software rendering enabled."

    else

        unset LIBGL_ALWAYS_SOFTWARE

        info "Default graphics rendering enabled."

    fi

}

# ============================================================
# DEBUG APPLICATION
# ============================================================

run_debug() {

    section "Running SuperTunnel Ubuntu"

    validate_flutter

    configure_rendering

    flutter pub get

    flutter run -d linux "$@"

}

# ============================================================
# CLEAN
# ============================================================

clean_project() {

    section "Cleaning Flutter Build"

    validate_flutter

    flutter clean

    success "Flutter build cleaned."

    info "Existing dist directory preserved."

}

# ============================================================
# VERIFY RELEASE
# ============================================================

verify_release() {

    section "Verifying Linux Release"

    [[ -x "$BUILD_DIR/$BINARY_NAME" ]] ||
        error "Linux executable missing: $BUILD_DIR/$BINARY_NAME"

    [[ -d "$BUILD_DIR/lib" ]] ||
        error "Shared library directory missing."

    [[ -d "$BUILD_DIR/data" ]] ||
        error "Flutter data directory missing."

    [[ -d "$BUILD_DIR/data/flutter_assets" ]] ||
        error "Flutter assets missing."

    info "Executable information..."

    file "$BUILD_DIR/$BINARY_NAME"

    echo

    info "Checking shared library dependencies..."

    local DEPENDENCIES

    DEPENDENCIES=$(
        ldd "$BUILD_DIR/$BINARY_NAME"
    )

    if grep -q 'not found' <<< "$DEPENDENCIES"; then

        printf '%s\n' "$DEPENDENCIES"

        error "Some shared libraries are missing."

    fi

    success "Executable dependencies verified."

    echo

    info "Release bundle size..."

    du -sh "$BUILD_DIR"

}

# ============================================================
# EXPORT RELEASE
# ============================================================

export_release() {

    section "Exporting Linux Release"

    mkdir -p "$DIST_ROOT"

    local STAGING_DIR
    local BACKUP

    STAGING_DIR=$(
        mktemp -d "$DIST_ROOT/.linux-build.XXXXXXXX"
    )

    BACKUP=""

    info "Copying Flutter release bundle..."

    if ! cp -a "$BUILD_DIR/." "$STAGING_DIR/"; then

        rm -rf -- "$STAGING_DIR"

        error "Failed to copy Linux application."

    fi

    chmod 755 "$STAGING_DIR"

    chmod 755 "$STAGING_DIR/$BINARY_NAME"

    if [[ -d "$DIST_DIR" ]]; then

        BACKUP="$DIST_ROOT/linux-$(date +%Y%m%d-%H%M%S)-$$"

        mv "$DIST_DIR" "$BACKUP"

        info "Previous release saved to $BACKUP"

    fi

    if ! mv "$STAGING_DIR" "$DIST_DIR"; then

        if [[ -n "$BACKUP" && -d "$BACKUP" ]]; then
            mv "$BACKUP" "$DIST_DIR"
        fi

        rm -rf -- "$STAGING_DIR"

        error "Failed to export release."

    fi

    success "Linux release exported."

}

# ============================================================
# BUILD RELEASE
# ============================================================

build_release() {

    section "Building SuperTunnel Ubuntu Release"

    check_project

    info "Compiling Flutter Linux application..."

    flutter build linux --release

    verify_release

    export_release

    echo
    echo "================================================"
    echo " SuperTunnel Ubuntu Build Complete"
    echo "================================================"
    echo
    echo "Version      : $(get_version)"
    echo "Application  : $APP_DESTINATION"
    echo "Architecture : $ARCH"
    echo

    du -sh "$DIST_DIR"

    echo

    success "Release build completed."

}

# ============================================================
# OPEN RELEASE
# ============================================================

open_release() {

    [[ -x "$APP_DESTINATION" ]] ||
        error "Release missing. Run ./scripts/ubuntu.sh build"

    configure_rendering

    info "Launching SuperTunnel..."

    exec "$APP_DESTINATION"

}

# ============================================================
# NETWORKMANAGER DIAGNOSTICS
# ============================================================

require_nmcli() {

    command -v nmcli >/dev/null 2>&1 ||
        error "NetworkManager is unavailable."

    systemctl is-active --quiet NetworkManager ||
        error "NetworkManager is not running."

}

vpn_status() {

    require_nmcli

    section "SuperTunnel VPN Status"

    nmcli connection show --active

    echo

    info "VPN interfaces"

    ip -brief address |
        grep -E 'nm-xfrm|10\.88\.0\.' || true

    echo

    info "Routing rules"

    ip -4 rule show

    echo

    info "Internet route"

    ip -4 route get 1.1.1.1 || true

    echo

    info "API route"

    ip -4 route get "$VPN_EXPECTED_IP" || true

    echo

    info "Public IPv4"

    local CURRENT_IP

    CURRENT_IP=$(
        curl -4fsS \
            --connect-timeout 5 \
            --max-time 10 \
            https://api.ipify.org ||
            true
    )

    echo "Expected VPN IPv4 : $VPN_EXPECTED_IP"
    echo "Current IPv4      : ${CURRENT_IP:-Unavailable}"

    if [[ "$CURRENT_IP" == "$VPN_EXPECTED_IP" ]]; then

        success "France VPN outbound IPv4 verified."

    else

        warning "France VPN outbound IPv4 not confirmed."

    fi

}

connect_vpn() {

    require_nmcli

    section "Connecting Existing NetworkManager Profile"

    nmcli connection show "$VPN_NAME" >/dev/null 2>&1 ||
        error "Existing manual VPN profile '$VPN_NAME' not found."

    nmcli --ask \
        --wait 60 \
        connection up id "$VPN_NAME"

    success "VPN connected."

    vpn_status

}

disconnect_vpn() {

    require_nmcli

    section "Disconnecting NetworkManager Profile"

    if nmcli -t -f NAME connection show --active |
        grep -Fxq "$VPN_NAME"
    then

        nmcli --wait 30 \
            connection down id "$VPN_NAME"

        success "VPN disconnected."

    else

        info "Manual VPN profile is already disconnected."

    fi

}

show_logs() {

    section "NetworkManager VPN Logs"

    sudo journalctl \
        -u NetworkManager \
        -n 100 \
        -f \
        --no-pager

}

# ============================================================
# HELP
# ============================================================

show_help() {

    echo
    echo "SuperTunnel Ubuntu commands"
    echo
    echo "  ./scripts/ubuntu.sh setup"
    echo "  ./scripts/ubuntu.sh check"
    echo "  ./scripts/ubuntu.sh run"
    echo "  ./scripts/ubuntu.sh build"
    echo "  ./scripts/ubuntu.sh rebuild"
    echo "  ./scripts/ubuntu.sh clean"
    echo "  ./scripts/ubuntu.sh open"
    echo "  ./scripts/ubuntu.sh info"
    echo "  ./scripts/ubuntu.sh connect"
    echo "  ./scripts/ubuntu.sh disconnect"
    echo "  ./scripts/ubuntu.sh status"
    echo "  ./scripts/ubuntu.sh logs"
    echo

}

# ============================================================
# MAIN
# ============================================================

validate_project

echo
echo "================================================"
echo " SuperTunnel Ubuntu"
echo "================================================"
echo
echo "Version      : $(get_version)"
echo "Project      : $PROJECT_ROOT"
echo "Platform     : Ubuntu"
echo "Architecture : $ARCH"
echo "Action       : $ACTION"
echo

case "$ACTION" in

    setup|install)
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

    info)
        show_info
        ;;

    connect)
        connect_vpn
        ;;

    disconnect)
        disconnect_vpn
        ;;

    reconnect)
        disconnect_vpn
        sleep 2
        connect_vpn
        ;;

    status|test)
        vpn_status
        ;;

    logs)
        show_logs
        ;;

    help|--help|-h)
        show_help
        ;;

    *)
        show_help
        exit 1
        ;;

esac