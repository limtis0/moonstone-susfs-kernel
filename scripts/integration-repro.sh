#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$SCRIPT_DIR/lib/common.sh"
. "$SCRIPT_DIR/lib/git.sh"

ROOT_DIR="$(repository_root)"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/work}"
KERNEL_DIR="${KERNEL_DIR:-$WORK_DIR/kernel}"
PINS="${PINS:-$ROOT_DIR/pins.env}"
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/moonstone-repro.XXXXXX")"
SCRATCH_DIR="$TMP_DIR/kernel"

cleanup() {
    git -C "$KERNEL_DIR" worktree remove --force "$SCRATCH_DIR" 2>/dev/null || true
    rm -rf "$TMP_DIR"
}

load_pins() {
    require_file "$PINS"
    . "$PINS"
    [ -n "${KERNEL_SHA:-}" ] || die "KERNEL_SHA is not set in $PINS"
    [ -n "${KERNEL_BASE_SHA:-}" ] || die "KERNEL_BASE_SHA is not set in $PINS"
}

require_kernel_commit() {
    require_directory "$KERNEL_DIR"
    git -C "$KERNEL_DIR" cat-file -e "$KERNEL_BASE_SHA^{commit}" 2>/dev/null ||
        die "base commit $KERNEL_BASE_SHA is not in $KERNEL_DIR; run make fetch"
}

reproduce_integration() {
    git -C "$KERNEL_DIR" worktree add -q --detach "$SCRATCH_DIR" "$KERNEL_BASE_SHA" ||
        die "cannot create a worktree at $KERNEL_BASE_SHA"
    KERNEL_DIR="$SCRATCH_DIR" "$SCRIPT_DIR/integrate.sh" --create --expect "$KERNEL_SHA"
}

main() {
    require_command git
    load_pins
    require_kernel_commit
    trap cleanup EXIT
    reproduce_integration
    log_info "integration $KERNEL_SHA reproduced from base $KERNEL_BASE_SHA"
}

main "$@"
