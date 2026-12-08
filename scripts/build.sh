#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"
source "$SCRIPT_DIR/lib/config.sh"
source "$SCRIPT_DIR/lib/git.sh"

ROOT_DIR="$(repository_root)"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/work}"
KERNEL_DIR="${KERNEL_DIR:-$WORK_DIR/kernel}"
SRC_DIR="${SRC_DIR:-$WORK_DIR/src}"
OUT_DIR="${OUT_DIR:-$WORK_DIR/out}"
PINS="${PINS:-$ROOT_DIR/pins.env}"
CLANG_DIR="$WORK_DIR/toolchain"
FRAGMENT="$ROOT_DIR/configs/moonstone_susfs.fragment"
STAMP="$OUT_DIR/.moonstone-source"
DEFCONFIG="${DEFCONFIG:-moonstone_defconfig}"
if command -v ccache >/dev/null 2>&1; then
    CC="${CC:-ccache clang}"
    HOSTCC="${HOSTCC:-ccache gcc}"
else
    CC="${CC:-clang}"
    HOSTCC="${HOSTCC:-gcc}"
fi
CROSS_COMPILE="${CROSS_COMPILE:-aarch64-linux-gnu-}"
CLANG_TRIPLE="${CLANG_TRIPLE:-aarch64-linux-gnu-}"
LD="${LD:-ld.lld}"
LLVM="${LLVM:-1}"
LLVM_IAS="${LLVM_IAS:-1}"
CCACHE_DIR="${CCACHE_DIR:-$WORK_DIR/ccache}"

export PATH="$CLANG_DIR/bin:$PATH"
export CCACHE_DIR

load_pins() {
    require_file "$PINS"
    . "$PINS"
    [ -n "${KERNEL_SHA:-}" ] || die "KERNEL_SHA is not set in $PINS"
}

require_valid_jobs() {
    if ! [[ "$JOBS" =~ ^[1-9][0-9]*$ ]]; then
        die "JOBS must be a positive integer: $JOBS"
    fi
}

kernel_make() {
    make -C "$SRC_DIR" O="$OUT_DIR" ARCH=arm64 \
        CC="$CC" \
        HOSTCC="$HOSTCC" \
        CROSS_COMPILE="$CROSS_COMPILE" \
        CLANG_TRIPLE="$CLANG_TRIPLE" \
        LD="$LD" \
        LLVM="$LLVM" \
        LLVM_IAS="$LLVM_IAS" \
        "$@"
}

require_kernel_commit() {
    require_directory "$KERNEL_DIR"
    git -C "$KERNEL_DIR" cat-file -e "$KERNEL_SHA^{commit}" 2>/dev/null ||
        die "pinned kernel commit $KERNEL_SHA is not in $KERNEL_DIR; run make fetch"
}

source_identity() {
    local tree
    tree="$(git -C "$KERNEL_DIR" rev-parse "$KERNEL_SHA^{tree}")" || die "cannot read the tree of $KERNEL_SHA"
    printf 'sha %s\ntree %s\n' "$KERNEL_SHA" "$tree"
}

export_source() {
    if is_git_checkout "$SRC_DIR"; then
        die "$SRC_DIR is a git checkout; the build input must be an export"
    fi
    log_info "exporting $KERNEL_SHA from $KERNEL_DIR"
    require_safe_destination "$SRC_DIR" "$WORK_DIR"
    rm -rf "$SRC_DIR"
    mkdir -p "$SRC_DIR"
    git -C "$KERNEL_DIR" archive --format=tar "$KERNEL_SHA" | tar -x -C "$SRC_DIR"
    [ ! -e "$SRC_DIR/.git" ] || die "$SRC_DIR is a git checkout; the build input must be an export"
    require_file "$SRC_DIR/Makefile"
}

prepare_out() {
    local expected
    local actual
    expected="$(source_identity)
srctree $(cd "$SRC_DIR" && pwd -P)"
    actual=""
    if [ -f "$STAMP" ]; then
        actual="$(cat "$STAMP")"
    fi
    if [ "$actual" != "$expected" ]; then
        require_safe_destination "$OUT_DIR" "$WORK_DIR"
        rm -rf "$OUT_DIR"
    fi
    mkdir -p "$OUT_DIR"
    printf '%s\n' "$expected" >"$STAMP"
}

apply_config_fragment() {
    local line
    require_file "$FRAGMENT"
    while IFS= read -r line || [ -n "$line" ]; do
        apply_config_line "$SRC_DIR" "$OUT_DIR/.config" "$line"
    done <"$FRAGMENT"
}

configure_kernel() {
    kernel_make "$DEFCONFIG"
    apply_config_fragment
    kernel_make olddefconfig
    kernel_make -j1 headers
}

build_kernel() {
    kernel_make -j"$JOBS"
}

assert_image_built() {
    local image="$OUT_DIR/arch/arm64/boot/Image"
    require_file "$image"
    [ -s "$image" ] || die "empty image: $image"
    log_info "image: $image"
}

require_build_inputs() {
    require_command make
    require_command git
    require_command tar
    require_executable "$CLANG_DIR/bin/clang"
    require_file "$FRAGMENT"
}

main() {
    require_valid_jobs
    load_pins
    require_build_inputs
    require_kernel_commit
    export_source
    prepare_out
    configure_kernel
    build_kernel
    assert_image_built
}

JOBS="${JOBS:-2}"
main "$@"
