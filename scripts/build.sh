#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/work}"
KERNEL_DIR="$WORK_DIR/kernel"
OUT_DIR="${OUT_DIR:-$WORK_DIR/out}"
CLANG_DIR="$WORK_DIR/toolchain"
DEFCONFIG="${DEFCONFIG:-moonstone_defconfig}"
FRAGMENT="$ROOT_DIR/configs/moonstone_susfs.fragment"
JOBS="${JOBS:-$(nproc)}"
CC="${CC:-clang}"
HOSTCC="${HOSTCC:-gcc}"

export PATH="$CLANG_DIR/bin:$PATH"
export CCACHE_DIR="${CCACHE_DIR:-$WORK_DIR/ccache}"

log() {
    printf '%s\n' "$*"
}

fail() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

kernel_make() {
    make -C "$KERNEL_DIR" O="$OUT_DIR" ARCH=arm64 CC="$CC" HOSTCC="$HOSTCC" LD=ld.lld LLVM=1 LLVM_IAS=1 "$@"
}

apply_fragment() {
    local symbol
    local value
    while IFS='=' read -r symbol value; do
        [ -n "$symbol" ] || continue
        case "$value" in
            y) "$KERNEL_DIR/scripts/config" --file "$OUT_DIR/.config" --enable "$symbol" ;;
            n) "$KERNEL_DIR/scripts/config" --file "$OUT_DIR/.config" --disable "$symbol" ;;
            *) "$KERNEL_DIR/scripts/config" --file "$OUT_DIR/.config" --set-str "$symbol" "$value" ;;
        esac
    done < "$FRAGMENT"
}

configure_kernel() {
    kernel_make "$DEFCONFIG"
    apply_fragment
    kernel_make olddefconfig
}

build_kernel() {
    kernel_make -j"$JOBS"
}

verify_image() {
    local image="$OUT_DIR/arch/arm64/boot/Image"
    [ -s "$image" ] || fail "missing $image"
    log "image: $image"
}

main() {
    configure_kernel
    build_kernel
    verify_image
}

main "$@"
