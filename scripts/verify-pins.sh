#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"
source "$SCRIPT_DIR/lib/git.sh"

ROOT_DIR="$(repository_root)"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/work}"
source "$ROOT_DIR/pins.env"

EXPECTED_CLANG_VERSION="11.0.2"

check_source() {
    local label="$1"
    local directory="$2"
    local sha="$3"
    assert_checkout "$directory" "$sha" "$label"
}

check_sources() {
    check_source kernel "$WORK_DIR/kernel" "$KERNEL_SHA"
    check_source bakasu "$WORK_DIR/bakasu" "$BAKASU_SHA"
    check_source susfs "$WORK_DIR/susfs" "$SUSFS_SHA"
    check_source anykernel3 "$WORK_DIR/anykernel3" "$AK3_SHA"
    check_source toolchain "$WORK_DIR/toolchain" "$CLANG_SHA"
}

check_clang_version() {
    local clang="$WORK_DIR/toolchain/bin/clang"
    local output
    local line
    require_executable "$clang"
    output="$("$clang" --version 2>&1)" || die "cannot run $clang"
    line="$(printf '%s\n' "$output" | head -n 1)"
    [[ "$line" == *"$EXPECTED_CLANG_VERSION"* ]] || die "clang version does not contain $EXPECTED_CLANG_VERSION: $line"
}

main() {
    require_command git
    check_sources
    check_clang_version
    log_info "pins verified"
}

main "$@"
