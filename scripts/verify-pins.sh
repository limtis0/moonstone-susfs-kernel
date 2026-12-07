#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"
source "$SCRIPT_DIR/lib/git.sh"

ROOT_DIR="$(repository_root)"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/work}"
source "$ROOT_DIR/pins.env"

EXPECTED_CLANG_VERSION="11.0.2"

check_sources() {
    assert_checkout "$WORK_DIR/kernel" "$KERNEL_SHA" "kernel"
    assert_checkout "$WORK_DIR/bakasu" "$BAKASU_SHA" "bakasu"
    assert_checkout "$WORK_DIR/susfs" "$SUSFS_SHA" "susfs"
    assert_checkout "$WORK_DIR/anykernel3" "$AK3_SHA" "anykernel3"
    assert_checkout "$WORK_DIR/toolchain" "$CLANG_SHA" "toolchain"
    assert_checkout "$WORK_DIR/wireguard" "$WIREGUARD_SHA" "wireguard"
}

read_clang_version_line() {
    local clang="$1"
    local output
    output="$("$clang" --version 2>&1)" || die "cannot run $clang"
    printf '%s\n' "$output" | head -n 1
}

check_clang_version() {
    local clang="$WORK_DIR/toolchain/bin/clang"
    local version_line
    require_executable "$clang"
    version_line="$(read_clang_version_line "$clang")"
    [[ "$version_line" == *"$EXPECTED_CLANG_VERSION"* ]] || die "clang version does not contain $EXPECTED_CLANG_VERSION: $version_line"
}

main() {
    require_command git
    check_sources
    check_clang_version
    log_info "pins verified"
}

main "$@"
