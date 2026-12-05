#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/work}"
KERNEL_DIR="$WORK_DIR/kernel"
OUT_DIR="${OUT_DIR:-$WORK_DIR/out}"
BASELINE="$ROOT_DIR/configs/abi-baseline.json"
IMAGE="$OUT_DIR/arch/arm64/boot/Image"

log() {
    printf '%s\n' "$*"
}

fail() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

read_baseline() {
    jq -r "$1" "$BASELINE"
}

kernel_make() {
    make -s -C "$KERNEL_DIR" O="$OUT_DIR" ARCH=arm64 CC=clang LD=ld.lld LLVM=1 LLVM_IAS=1 "$@"
}

check_config() {
    local symbol
    local expected
    local actual
    while IFS=$'\t' read -r symbol expected; do
        actual="$(grep -E "^${symbol}=" "$OUT_DIR/.config" | head -1 | cut -d= -f2-)"
        [ "$actual" = "$expected" ] || fail "$symbol expected $expected got $actual"
    done < <(jq -r '.required_config | to_entries[] | "\(.key)\t\(.value)"' "$BASELINE")
}

check_release() {
    local expected
    local actual
    expected="$(read_baseline '.kernel_release')"
    actual="$(kernel_make kernelrelease)"
    [ "$actual" = "$expected" ] || fail "kernel release expected $expected got $actual"
}

check_banner() {
    local expected
    local banner
    expected="$(read_baseline '.kernel_release')"
    banner="$(strings "$IMAGE" | grep -m1 'Linux version' || true)"
    [[ "$banner" == *"$expected"* ]] || fail "linux_banner mismatch: $banner"
}

check_vermagic() {
    local expected
    local module
    expected="$(read_baseline '.vermagic')"
    [ "$expected" = "SKIP" ] && return
    module="$(find "$OUT_DIR" -name '*.ko' -print -quit)"
    [ -n "$module" ] || return
    modinfo -F vermagic "$module" | grep -Fq "$expected" || fail "vermagic mismatch for $module"
}

main() {
    command -v jq >/dev/null 2>&1 || fail "missing jq"
    [ -s "$IMAGE" ] || fail "missing $IMAGE"
    check_config
    check_release
    check_banner
    check_vermagic
    log "abi gate passed"
}

main "$@"
