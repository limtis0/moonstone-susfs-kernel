#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"
source "$SCRIPT_DIR/lib/git.sh"

ROOT_DIR="$(repository_root)"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/work}"
PINS="${PINS:-$ROOT_DIR/pins.env}"

load_pins() {
    require_file "$PINS"
    . "$PINS"
    [ -n "${KERNEL_BASE_SHA:-}" ] || die "KERNEL_BASE_SHA is not set in $PINS"
}

fetch_sources() {
    fetch_pinned kernel "$KERNEL_REPO" "$KERNEL_REF" "$KERNEL_SHA" "$WORK_DIR/kernel" 2
    ensure_commit "$WORK_DIR/kernel" "$KERNEL_BASE_SHA"
    assert_ref_target "$WORK_DIR/kernel" "$KERNEL_REF" "$KERNEL_SHA"
    fetch_pinned bakasu "$BAKASU_REPO" "$BAKASU_REF" "$BAKASU_SHA" "$WORK_DIR/bakasu"
    fetch_pinned susfs "$SUSFS_REPO" "$SUSFS_REF" "$SUSFS_SHA" "$WORK_DIR/susfs"
    fetch_pinned susfs-backport "$SUSFS_BACKPORT_REPO" "$SUSFS_BACKPORT_REF" \
        "$SUSFS_BACKPORT_SHA" "$WORK_DIR/susfs-backport"
    fetch_pinned anykernel3 "$AK3_REPO" "$AK3_REF" "$AK3_SHA" "$WORK_DIR/anykernel3"
    fetch_pinned toolchain "$CLANG_REPO" "$CLANG_REF" "$CLANG_SHA" "$WORK_DIR/toolchain"
    fetch_pinned wireguard "$WIREGUARD_REPO" "$WIREGUARD_REF" "$WIREGUARD_SHA" "$WORK_DIR/wireguard"
}

main() {
    require_command git
    load_pins
    mkdir -p "$WORK_DIR"
    fetch_sources
    require_executable "$WORK_DIR/toolchain/bin/clang"
    log_info "pinned sources fetched and verified"
}

main "$@"
