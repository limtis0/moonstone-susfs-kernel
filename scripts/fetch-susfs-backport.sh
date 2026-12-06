#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

. "$ROOT_DIR/pins.env"

DESTINATION="${1:-$ROOT_DIR/work/susfs-backport}"

clone_pinned_backport() {
    local destination="$1"
    rm -rf "$destination"
    git clone -q "$SUSFS_BACKPORT_REPO" "$destination"
    git -C "$destination" checkout -q --detach "$SUSFS_BACKPORT_SHA"
}

report_head_commit() {
    local destination="$1"
    printf '%s\n' "$(git -C "$destination" rev-parse HEAD)"
}

clone_pinned_backport "$DESTINATION"
report_head_commit "$DESTINATION"
