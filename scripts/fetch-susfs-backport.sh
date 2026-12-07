#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$SCRIPT_DIR/lib/common.sh"

ROOT_DIR="$(repository_root)"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/work}"
. "$ROOT_DIR/pins.env"

DESTINATION="${1:-$WORK_DIR/susfs-backport}"

clone_pinned_backport() {
    local destination="$1"
    require_safe_destination "$destination" "$WORK_DIR"
    rm -rf "$destination"
    git clone -q --depth 1 "$SUSFS_BACKPORT_REPO" "$destination"
    if ! git -C "$destination" cat-file -e "$SUSFS_BACKPORT_SHA^{commit}" 2>/dev/null; then
        git -C "$destination" fetch -q --depth 1 origin "$SUSFS_BACKPORT_SHA"
    fi
    git -C "$destination" checkout -q --detach "$SUSFS_BACKPORT_SHA"
}

assert_pinned_head() {
    local destination="$1"
    local head
    head="$(git -C "$destination" rev-parse HEAD)"
    [ "$head" = "$SUSFS_BACKPORT_SHA" ] || die "backport HEAD $head does not match pinned $SUSFS_BACKPORT_SHA"
}

report_head_commit() {
    local destination="$1"
    printf '%s\n' "$(git -C "$destination" rev-parse HEAD)"
}

main() {
    require_command git
    mkdir -p "$WORK_DIR"
    clone_pinned_backport "$DESTINATION"
    assert_pinned_head "$DESTINATION"
    report_head_commit "$DESTINATION"
}

main "$@"
