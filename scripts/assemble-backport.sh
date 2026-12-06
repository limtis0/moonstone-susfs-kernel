#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

. "$ROOT_DIR/pins.env"

KERNEL_DIR="${KERNEL_DIR:-$ROOT_DIR/work/kernel}"
BACKPORT_DIR="${BACKPORT_DIR:-$ROOT_DIR/work/susfs-backport}"
DESTINATION="${1:-$ROOT_DIR/work/assembled}"

require_kernel_checkout() {
    [ -d "$KERNEL_DIR/.git" ] || {
        echo "missing kernel repo: $KERNEL_DIR" >&2; exit 1
    }
}

require_backport_tree() {
    [ -f "$BACKPORT_DIR/scripts/apply.sh" ] || {
        echo "missing backport: $BACKPORT_DIR" >&2; exit 1
    }
}

export_kernel_tree() {
    rm -rf "$DESTINATION"
    mkdir -p "$DESTINATION"
    git -C "$KERNEL_DIR" archive HEAD | tar -x -C "$DESTINATION"
}

apply_backport() {
    "$BACKPORT_DIR/scripts/apply.sh" "$DESTINATION"
}

require_kernel_checkout
require_backport_tree
export_kernel_tree
apply_backport
