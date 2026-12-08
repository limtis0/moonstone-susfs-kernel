#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$SCRIPT_DIR/lib/common.sh"
. "$SCRIPT_DIR/lib/git.sh"

ROOT_DIR="$(repository_root)"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/work}"
OUT_DIR="${OUT_DIR:-$WORK_DIR/out}"
AK3_DIR="$WORK_DIR/anykernel3"
STAGE_DIR="$WORK_DIR/ak3-stage"
IMAGE="$OUT_DIR/arch/arm64/boot/Image"
SOURCE_STAMP="$OUT_DIR/.moonstone-source"
DIST_DIR="$ROOT_DIR/dist"
VERSION="${VERSION:-$(date -u +%Y%m%d-%H%M%S)}"
ZIP="$DIST_DIR/moonstone-susfs-${VERSION}-ak3.zip"
PINS="${PINS:-$ROOT_DIR/pins.env}"
KERNEL_RELEASE_FILE="$OUT_DIR/include/config/kernel.release"
BUILD_INFO="$DIST_DIR/build-info.json"

load_pins() {
    require_file "$PINS"
    . "$PINS"
    [ -n "${KERNEL_SHA:-}" ] || die "KERNEL_SHA is not set in $PINS"
    [ -n "${KERNEL_BASE_SHA:-}" ] || die "KERNEL_BASE_SHA is not set in $PINS"
}

stamp_value() {
    local key="$1"
    require_file "$SOURCE_STAMP"
    sed -n "s/^${key} //p" "$SOURCE_STAMP" | head -n 1
}

require_package_inputs() {
    require_directory "$AK3_DIR"
    is_git_checkout "$AK3_DIR" || die "anykernel3 is not a git checkout: $AK3_DIR"
    require_file "$ROOT_DIR/anykernel/anykernel.sh"
    require_file "$IMAGE"
    [ -s "$IMAGE" ] || die "empty $IMAGE"
}

check_source_stamp() {
    local recorded
    recorded="$(stamp_value sha)"
    [ "$recorded" = "$KERNEL_SHA" ] || die "build output is from ${recorded:-<none>}, pinned $KERNEL_SHA"
}

stage_anykernel_files() {
    require_safe_destination "$STAGE_DIR" "$WORK_DIR"
    rm -rf "$STAGE_DIR"
    mkdir -p "$STAGE_DIR"
    git -C "$AK3_DIR" archive --format=tar "$AK3_SHA" | tar -x -C "$STAGE_DIR"
    cp "$ROOT_DIR/anykernel/anykernel.sh" "$STAGE_DIR/anykernel.sh"
    cp "$IMAGE" "$STAGE_DIR/Image"
    mkdir -p "$DIST_DIR"
    cp "$IMAGE" "$DIST_DIR/Image"
}

read_kernel_release() {
    cat "$KERNEL_RELEASE_FILE"
}

write_build_info_json() {
    local kernel_release="$1"
    local image_sha256="$2"
    jq -n \
        --arg version "$VERSION" \
        --arg kernel_release "$kernel_release" \
        --arg image_sha256 "$image_sha256" \
        --arg kernel_sha "$KERNEL_SHA" \
        --arg kernel_base_sha "$KERNEL_BASE_SHA" \
        --arg bakasu_sha "$BAKASU_SHA" \
        --arg susfs_sha "$SUSFS_SHA" \
        --arg susfs_backport_sha "$SUSFS_BACKPORT_SHA" \
        --arg ak3_sha "$AK3_SHA" \
        --arg clang_sha "$CLANG_SHA" \
        --arg wireguard_sha "$WIREGUARD_SHA" \
        '{version: $version, kernel_release: $kernel_release, image_sha256: $image_sha256, kernel_sha: $kernel_sha, kernel_base_sha: $kernel_base_sha, bakasu_sha: $bakasu_sha, susfs_sha: $susfs_sha, susfs_backport_sha: $susfs_backport_sha, ak3_sha: $ak3_sha, clang_sha: $clang_sha, wireguard_sha: $wireguard_sha}' \
        >"$BUILD_INFO"
}

copy_build_info_to_anykernel() {
    cp "$BUILD_INFO" "$STAGE_DIR/build-info.json"
}

write_build_info() {
    local kernel_release
    local image_sha256
    require_file "$KERNEL_RELEASE_FILE"
    require_file "$IMAGE"
    kernel_release="$(read_kernel_release)"
    image_sha256="$(sha256_file "$IMAGE")"
    mkdir -p "$DIST_DIR"
    write_build_info_json "$kernel_release" "$image_sha256"
    copy_build_info_to_anykernel
}

create_anykernel_zip() {
    mkdir -p "$DIST_DIR"
    rm -f "$ZIP"
    (cd "$STAGE_DIR" && zip -r -q "$ZIP" . -x '.git' '.git/*' 'README.md')
}

write_checksums() {
    local zip_name
    zip_name="$(basename "$ZIP")"
    {
        printf '%s  %s\n' "$(sha256_file "$DIST_DIR/$zip_name")" "$zip_name"
        printf '%s  %s\n' "$(sha256_file "$DIST_DIR/Image")" "Image"
        printf '%s  %s\n' "$(sha256_file "$DIST_DIR/build-info.json")" "build-info.json"
    } >"$DIST_DIR/sha256sums.txt"
}

main() {
    require_command zip
    require_command jq
    require_command git
    load_pins
    require_package_inputs
    check_source_stamp
    stage_anykernel_files
    write_build_info
    create_anykernel_zip
    write_checksums
    log_info "package: $ZIP"
}

main "$@"
