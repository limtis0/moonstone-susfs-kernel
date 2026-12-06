#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$SCRIPT_DIR/lib/common.sh"
. "$SCRIPT_DIR/lib/git.sh"
. "$SCRIPT_DIR/lib/config.sh"

ROOT_DIR="$(repository_root)"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/work}"
KERNEL_DIR="$WORK_DIR/kernel"
OUT_DIR="${OUT_DIR:-$WORK_DIR/out}"
BASELINE="$ROOT_DIR/configs/abi-baseline.json"
PINS="$ROOT_DIR/pins.env"
CONFIG="$OUT_DIR/.config"
IMAGE="$OUT_DIR/arch/arm64/boot/Image"

export PATH="$WORK_DIR/toolchain/bin:$PATH"

require_file "$PINS"
. "$PINS"

baseline_value() {
    jq -r "$1" "$BASELINE"
}

kernel_make() {
    make -s -C "$KERNEL_DIR" O="$OUT_DIR" ARCH=arm64 CC=clang LD=ld.lld LLVM=1 LLVM_IAS=1 "$@"
}

assert_config_symbol() {
    local symbol="$1"
    local expected="$2"
    local actual
    actual="$(config_value "$CONFIG" "$symbol")"
    [ "$actual" = "$expected" ] || die "$symbol expected $expected got ${actual:-<unset>}"
}

check_config() {
    local symbol
    local expected
    require_file "$BASELINE"
    require_file "$CONFIG"
    while IFS=$'\t' read -r symbol expected; do
        [ -n "$symbol" ] || continue
        assert_config_symbol "$symbol" "$expected"
    done < <(jq -r '.required_config | to_entries[] | "\(.key)\t\(.value)"' "$BASELINE")
}

check_release() {
    local expected
    local actual
    expected="$(baseline_value '.kernel_release')"
    actual="$(kernel_make kernelrelease)" || die "make kernelrelease failed"
    [ "$actual" = "$expected" ] || die "kernel release expected $expected got $actual"
}

check_banner() {
    local expected
    local banner
    expected="$(baseline_value '.kernel_release')"
    banner="$(grep -a -m1 -o 'Linux version [^[:space:]]*' "$IMAGE")" || die "linux_banner not found in $IMAGE"
    [[ "$banner" == *"$expected"* ]] || die "linux_banner mismatch: $banner"
}

check_vermagic() {
    local expected
    local module
    local vermagic
    expected="$(baseline_value '.vermagic')"
    [ -n "$expected" ] || die "vermagic baseline is empty"
    [ "$expected" != "SKIP" ] || die "vermagic baseline must not be SKIP"
    module="$(find "$OUT_DIR" -name '*.ko' -print -quit)"
    [ -n "$module" ] || die "no module found under $OUT_DIR for vermagic check"
    require_command modinfo
    vermagic="$(modinfo -F vermagic "$module")" || die "cannot read vermagic from $module"
    case "$vermagic" in
        *"$expected"*) ;;
        *) die "vermagic mismatch for $module: $vermagic" ;;
    esac
}

check_source() {
    local expected
    expected="$(baseline_value '.kernel_sha')"
    [ "$expected" != "UNPINNED" ] || die "kernel_sha is UNPINNED in $BASELINE"
    [ "$KERNEL_SHA" != "UNPINNED" ] || die "KERNEL_SHA is UNPINNED in $PINS"
    require_command git
    assert_checkout "$KERNEL_DIR" "$KERNEL_SHA" "kernel"
    [ "$expected" = "$KERNEL_SHA" ] || die "baseline kernel_sha $expected does not match $PINS $KERNEL_SHA"
}

main() {
    require_command jq
    require_command make
    require_file "$IMAGE"
    [ -s "$IMAGE" ] || die "empty $IMAGE"
    check_source
    check_config
    check_release
    check_banner
    check_vermagic
    log_info "abi gate passed"
}

main "$@"
