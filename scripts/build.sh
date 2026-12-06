#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"
source "$SCRIPT_DIR/lib/config.sh"

ROOT_DIR="$(repository_root)"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/work}"
KERNEL_DIR="$WORK_DIR/kernel"
OUT_DIR="${OUT_DIR:-$WORK_DIR/out}"
CLANG_DIR="$WORK_DIR/toolchain"
FRAGMENT="$ROOT_DIR/configs/moonstone_susfs.fragment"
DEFCONFIG="${DEFCONFIG:-moonstone_defconfig}"
CC="${CC:-clang}"
HOSTCC="${HOSTCC:-gcc}"
CROSS_COMPILE="${CROSS_COMPILE:-aarch64-linux-gnu-}"
CLANG_TRIPLE="${CLANG_TRIPLE:-aarch64-linux-gnu-}"
LD="${LD:-ld.lld}"
LLVM="${LLVM:-1}"
LLVM_IAS="${LLVM_IAS:-1}"
CCACHE_DIR="${CCACHE_DIR:-$WORK_DIR/ccache}"

export PATH="$CLANG_DIR/bin:$PATH"
export CCACHE_DIR

detect_cpu_count() {
    if command -v nproc >/dev/null 2>&1; then
        nproc
    else
        getconf _NPROCESSORS_ONLN
    fi
}

require_valid_jobs() {
    if ! [[ "$JOBS" =~ ^[1-9][0-9]*$ ]]; then
        die "JOBS must be a positive integer: $JOBS"
    fi
}

kernel_make() {
    make -C "$KERNEL_DIR" O="$OUT_DIR" ARCH=arm64 \
        CC="$CC" \
        HOSTCC="$HOSTCC" \
        CROSS_COMPILE="$CROSS_COMPILE" \
        CLANG_TRIPLE="$CLANG_TRIPLE" \
        LD="$LD" \
        LLVM="$LLVM" \
        LLVM_IAS="$LLVM_IAS" \
        "$@"
}

apply_config_fragment() {
    local line
    require_file "$FRAGMENT"
    while IFS= read -r line || [ -n "$line" ]; do
        apply_config_line "$KERNEL_DIR" "$OUT_DIR/.config" "$line"
    done <"$FRAGMENT"
}

configure_kernel() {
    kernel_make "$DEFCONFIG"
    apply_config_fragment
    kernel_make olddefconfig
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
    require_directory "$KERNEL_DIR"
    require_executable "$CLANG_DIR/bin/clang"
    require_file "$FRAGMENT"
}

main() {
    require_valid_jobs
    require_build_inputs
    configure_kernel
    build_kernel
    assert_image_built
}

JOBS="${JOBS:-$(detect_cpu_count)}"
main "$@"
