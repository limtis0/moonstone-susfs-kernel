#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"
source "$SCRIPT_DIR/lib/git.sh"
source "$SCRIPT_DIR/lib/integration.sh"

ROOT_DIR="$(repository_root)"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/work}"
PATCHES_DIR="${PATCHES_DIR:-$ROOT_DIR/patches/kernel}"
PINS="${PINS:-$ROOT_DIR/pins.env}"

EXPECTED_CLANG_VERSION="11.0.2"
PINNED_SOURCES=(kernel bakasu susfs susfs-backport anykernel3 toolchain wireguard)

pin_variable() {
    case "$1" in
        kernel) printf 'KERNEL_SHA\n' ;;
        bakasu) printf 'BAKASU_SHA\n' ;;
        susfs) printf 'SUSFS_SHA\n' ;;
        susfs-backport) printf 'SUSFS_BACKPORT_SHA\n' ;;
        anykernel3) printf 'AK3_SHA\n' ;;
        toolchain) printf 'CLANG_SHA\n' ;;
        wireguard) printf 'WIREGUARD_SHA\n' ;;
        *) die "unknown source: $1" ;;
    esac
}

pinned_sha() {
    local name
    name="$(pin_variable "$1")"
    printf '%s\n' "${!name:-}"
}

check_pins_format() {
    local label name value
    [ -n "${KERNEL_REF:-}" ] || die "KERNEL_REF is not set in $PINS"
    for label in "${PINNED_SOURCES[@]}"; do
        name="$(pin_variable "$label")"
        value="${!name:-}"
        [[ "$value" =~ ^[0-9a-f]{40}$ ]] || die "$name is not pinned to a full commit SHA: ${value:-<unset>}"
    done
    [[ "${KERNEL_BASE_SHA:-}" =~ ^[0-9a-f]{40}$ ]] ||
        die "KERNEL_BASE_SHA is not pinned to a full commit SHA: ${KERNEL_BASE_SHA:-<unset>}"
}

check_kernel() {
    assert_checkout "$WORK_DIR/kernel" "$KERNEL_SHA" "kernel"
    assert_clean_checkout "$WORK_DIR/kernel" "kernel"
    assert_ref_target "$WORK_DIR/kernel" "$KERNEL_REF" "$KERNEL_SHA"
    check_integration "$WORK_DIR/kernel" "$PATCHES_DIR"
}

check_other_sources() {
    local label
    for label in "${PINNED_SOURCES[@]}"; do
        if [ "$label" = kernel ]; then
            continue
        fi
        assert_checkout "$WORK_DIR/$label" "$(pinned_sha "$label")" "$label"
        assert_clean_checkout "$WORK_DIR/$label" "$label"
    done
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
    load_pins "$PINS"
    check_pins_format
    check_kernel
    check_other_sources
    check_clang_version
    log_info "pins verified"
}

main "$@"
