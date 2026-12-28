#!/usr/bin/env bash

# ============================================================
# SuperTunnel Cross-Platform Development Launcher
# ============================================================

set -euo pipefail

SCRIPT_DIR="$(
    cd "$(dirname "${BASH_SOURCE[0]}")"
    pwd
)"

case "$(uname -s)" in

    Darwin)

        exec bash "$SCRIPT_DIR/macos.sh" run "$@"

        ;;

    Linux)

        exec bash "$SCRIPT_DIR/ubuntu.sh" run "$@"

        ;;

    *)

        echo "[ERROR] Unsupported platform: $(uname -s)"

        exit 1

        ;;

esac