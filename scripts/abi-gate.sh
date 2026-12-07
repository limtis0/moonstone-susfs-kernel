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

regex_escape() {
    printf '%s' "$1" | sed 's/[][\.*^$/]/\\&/g'
}

git_checkout() {
    [ -d "$KERNEL_DIR/.git" ]
}

image_release() {
    local expected
    local escaped
    local token
    expected="$(baseline_value '.kernel_release')"
    escaped="$(regex_escape "$expected")"
    token="$(LC_ALL=C grep -a -o -E -m1 "Linux version ${escaped}[/0-9a-f]*" "$IMAGE" | head -n1 || true)"
    [ -n "$token" ] || return 1
    printf '%s\n' "${token#Linux version }"
}

release_with_git_suffix() {
    local actual="$1"
    local expected="$2"
    local suffix
    local head
    git_checkout || return 1
    case "$actual" in
        "$expected"/*) ;;
        *) return 1 ;;
    esac
    suffix="${actual#"$expected"/}"
    [[ "$suffix" =~ ^[0-9a-f]{7,40}$ ]] || return 1
    head="$(git -C "$KERNEL_DIR" rev-parse HEAD 2>/dev/null)" || return 1
    case "$head" in
        "$suffix"*) ;;
        *) return 1 ;;
    esac
}

release_matches() {
    local actual="$1"
    local expected="$2"
    [ "$actual" = "$expected" ] && return 0
    release_with_git_suffix "$actual" "$expected"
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
    local tree
    local tree_release
    expected="$(baseline_value '.kernel_release')"
    actual="$(image_release)" || die "no linux_banner for kernel release $expected in $IMAGE"
    release_matches "$actual" "$expected" || die "kernel release expected $expected got $actual"
    tree="$(kernel_make kernelrelease)" || die "make kernelrelease failed"
    tree_release="$(printf '%s\n' "$tree" | sed 's|/[0-9a-f]\{7,40\}$||')"
    [ "$tree_release" = "$expected" ] || die "make kernelrelease reports $tree, expected $expected"
}

check_banner() {
    local expected
    local banner
    expected="$(baseline_value '.kernel_release')"
    banner="$(image_release)" || die "linux_banner for kernel release $expected not found in $IMAGE"
    release_matches "$banner" "$expected" || die "linux_banner mismatch: $banner"
}

check_vermagic() {
    local expected
    local release
    local escaped
    local module
    local image_vermagic
    local vermagic
    expected="$(baseline_value '.vermagic')"
    release="$(baseline_value '.kernel_release')"
    [ -n "$expected" ] || die "vermagic baseline is empty"
    [ "$expected" != "SKIP" ] || die "vermagic baseline must not be SKIP"
    escaped="$(regex_escape "$release")"
    image_vermagic="$(LC_ALL=C grep -a -o -E -m1 "${escaped} [ -~]*aarch64" "$IMAGE" | head -n1 || true)"
    [ -n "$image_vermagic" ] || die "no vermagic string in $IMAGE"
    module="$(find "$OUT_DIR" -name '*.ko' -print -quit)"
    if [ -n "$module" ]; then
        require_command modinfo
        vermagic="$(modinfo -F vermagic "$module")" || die "cannot read vermagic from $module"
        [ "$vermagic" = "$image_vermagic" ] || die "module/image vermagic disagree: $vermagic vs $image_vermagic"
    fi
    [ "$image_vermagic" = "$expected" ] || die "vermagic mismatch: $image_vermagic"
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
