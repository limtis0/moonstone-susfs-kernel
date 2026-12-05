#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/work}"
KERNEL_REPO="${KERNEL_REPO:-https://github.com/crdroidandroid/android_kernel_xiaomi_sm6375.git}"
KERNEL_REF="${KERNEL_REF:-14.0}"
BAKASU_REPO="${BAKASU_REPO:-https://github.com/Baka-SU/BakaSU.git}"
BAKASU_REF="${BAKASU_REF:-v4.2.0-rc3}"
SUSFS_REPO="${SUSFS_REPO:-https://gitlab.com/simonpunk/susfs4ksu.git}"
SUSFS_REF="${SUSFS_REF:-kernel-5.4}"
AK3_REPO="${AK3_REPO:-https://github.com/osm0sis/AnyKernel3.git}"
AK3_REF="${AK3_REF:-master}"
CLANG_REPO="${CLANG_REPO:-https://github.com/prorooter007/android_prebuilts_clang_host_linux-x86_clang-6877366.git}"
CLANG_REF="${CLANG_REF:-11.0}"

log() {
    printf '%s\n' "$*"
}

fail() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

require() {
    command -v "$1" >/dev/null 2>&1 || fail "missing command: $1"
}

clone_ref() {
    local repo="$1"
    local ref="$2"
    local destination="$3"
    if [ -d "$destination/.git" ]; then
        log "reuse $destination"
        return
    fi
    if [[ "$ref" =~ ^[0-9a-f]{40}$ ]]; then
        git init -q "$destination"
        git -C "$destination" remote add origin "$repo"
        git -C "$destination" fetch -q --depth 1 origin "$ref"
        git -C "$destination" checkout -q FETCH_HEAD
    else
        git clone -q --depth 1 --branch "$ref" "$repo" "$destination"
    fi
}

main() {
    require git
    mkdir -p "$WORK_DIR"
    clone_ref "$CLANG_REPO" "$CLANG_REF" "$WORK_DIR/toolchain"
    clone_ref "$KERNEL_REPO" "$KERNEL_REF" "$WORK_DIR/kernel"
    clone_ref "$BAKASU_REPO" "$BAKASU_REF" "$WORK_DIR/bakasu"
    clone_ref "$SUSFS_REPO" "$SUSFS_REF" "$WORK_DIR/susfs"
    clone_ref "$AK3_REPO" "$AK3_REF" "$WORK_DIR/anykernel3"
    [ -x "$WORK_DIR/toolchain/bin/clang" ] || fail "toolchain does not contain bin/clang"
    log "sources fetched"
}

main "$@"
