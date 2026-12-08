#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$SCRIPT_DIR/lib/common.sh"
. "$SCRIPT_DIR/lib/git.sh"
. "$SCRIPT_DIR/lib/config.sh"

ROOT_DIR="$(repository_root)"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/work}"
KERNEL_DIR="${KERNEL_DIR:-$WORK_DIR/kernel}"
SRC_DIR="${SRC_DIR:-$WORK_DIR/src}"
OUT_DIR="${OUT_DIR:-$WORK_DIR/out}"
BASELINE="$ROOT_DIR/configs/abi-baseline.json"
PINS="${PINS:-$ROOT_DIR/pins.env}"
CONFIG="$OUT_DIR/.config"
IMAGE="$OUT_DIR/arch/arm64/boot/Image"
SOURCE_STAMP="$OUT_DIR/.moonstone-source"

baseline_value() {
    jq -r "$1" "$BASELINE"
}

regex_escape() {
    printf '%s' "$1" | sed 's/[][\.*^$/]/\\&/g'
}

stamp_value() {
    local key="$1"
    require_file "$SOURCE_STAMP"
    sed -n "s/^${key} //p" "$SOURCE_STAMP" | head -n 1
}

image_release() {
    local expected
    local escaped
    local token
    expected="$(baseline_value '.kernel_release')"
    escaped="$(regex_escape "$expected")"
    token="$(LC_ALL=C grep -a -o -E -m1 "Linux version ${escaped}[^ ]*" "$IMAGE" | head -n1 || true)"
    [ -n "$token" ] || return 1
    printf '%s\n' "${token#Linux version }"
}

kernel_make() {
    make -s -C "$SRC_DIR" O="$OUT_DIR" ARCH=arm64 CC=clang LD=ld.lld LLVM=1 LLVM_IAS=1 "$@"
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

check_source_stamp() {
    local recorded_sha
    local recorded_tree
    local expected_tree
    [ ! -e "$SRC_DIR/.git" ] || die "$SRC_DIR is a git checkout; the build input must be an export"
    recorded_sha="$(stamp_value sha)"
    [ "$recorded_sha" = "$KERNEL_SHA" ] || die "build stamp records ${recorded_sha:-<none>}, pinned $KERNEL_SHA"
    expected_tree="$(git -C "$KERNEL_DIR" rev-parse "$KERNEL_SHA^{tree}" 2>/dev/null)" ||
        die "cannot read the tree of $KERNEL_SHA in $KERNEL_DIR"
    recorded_tree="$(stamp_value tree)"
    [ "$recorded_tree" = "$expected_tree" ] ||
        die "build stamp records tree ${recorded_tree:-<none>}, $KERNEL_SHA is $expected_tree"
}

check_source() {
    local baseline_sha
    baseline_sha="$(baseline_value '.kernel_sha')"
    [ "$baseline_sha" != "UNPINNED" ] || die "kernel_sha is UNPINNED in $BASELINE"
    [ -n "${KERNEL_SHA:-}" ] || die "KERNEL_SHA is not pinned in $PINS"
    [ "$KERNEL_SHA" != "UNPINNED" ] || die "KERNEL_SHA is UNPINNED in $PINS"
    [ "$baseline_sha" = "$KERNEL_SHA" ] || die "baseline kernel_sha $baseline_sha does not match $PINS $KERNEL_SHA"
    check_source_stamp
}

check_release() {
    local expected
    local actual
    local tree_release
    expected="$(baseline_value '.kernel_release')"
    actual="$(image_release)" || die "no linux_banner for kernel release $expected in $IMAGE"
    [ "$actual" = "$expected" ] || die "kernel release expected $expected got $actual"
    require_directory "$SRC_DIR"
    tree_release="$(kernel_make kernelrelease)" || die "make kernelrelease failed"
    [ "$tree_release" = "$expected" ] || die "make kernelrelease reports $tree_release, expected $expected"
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
    image_vermagic="$(LC_ALL=C grep -a -o -E -m1 "${escaped}[^ ]* [ -~]*aarch64" "$IMAGE" | head -n1 || true)"
    [ -n "$image_vermagic" ] || die "no vermagic string in $IMAGE"
    module="$(find "$OUT_DIR" -name '*.ko' -print -quit)"
    if [ -n "$module" ]; then
        require_command modinfo
        vermagic="$(modinfo -F vermagic "$module")" || die "cannot read vermagic from $module"
        [ "$vermagic" = "$image_vermagic" ] || die "module/image vermagic disagree: $vermagic vs $image_vermagic"
    fi
    [ "$image_vermagic" = "$expected" ] || die "vermagic mismatch: $image_vermagic"
}

main() {
    require_command jq
    require_command make
    require_file "$PINS"
    . "$PINS"
    export PATH="$WORK_DIR/toolchain/bin:$PATH"
    require_file "$IMAGE"
    [ -s "$IMAGE" ] || die "empty $IMAGE"
    check_source
    check_config
    check_release
    check_vermagic
    log_info "abi gate passed"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
