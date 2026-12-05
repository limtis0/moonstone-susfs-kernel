#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/work}"
OUT_DIR="${OUT_DIR:-$WORK_DIR/out}"
AK3_DIR="$WORK_DIR/anykernel3"
IMAGE="$OUT_DIR/arch/arm64/boot/Image"
DIST_DIR="$ROOT_DIR/dist"
VERSION="${VERSION:-$(date -u +%Y%m%d-%H%M%S)}"
ZIP="$DIST_DIR/moonstone-susfs-${VERSION}-ak3.zip"

log() {
    printf '%s\n' "$*"
}

fail() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

prepare_anykernel() {
    [ -s "$IMAGE" ] || fail "missing $IMAGE"
    [ -d "$AK3_DIR" ] || fail "missing $AK3_DIR"
    cp "$ROOT_DIR/anykernel/anykernel.sh" "$AK3_DIR/anykernel.sh"
    cp "$IMAGE" "$AK3_DIR/Image"
}

package_zip() {
    mkdir -p "$DIST_DIR"
    (cd "$AK3_DIR" && zip -r -q "$ZIP" . -x '.git/*' -x 'README.md' -x 'patch/*')
}

write_build_info() {
    local kernel_release
    local image_sha256
    kernel_release="$(cat "$OUT_DIR/include/config/kernel.release" 2>/dev/null || printf 'unknown')"
    image_sha256="$(sha256sum "$IMAGE" | cut -d' ' -f1)"
    jq -n \
        --arg version "$VERSION" \
        --arg kernel_release "$kernel_release" \
        --arg image_sha256 "$image_sha256" \
        --arg bakasu_ref "${BAKASU_REF:-}" \
        --arg susfs_ref "${SUSFS_REF:-}" \
        '{version: $version, kernel_release: $kernel_release, image_sha256: $image_sha256, bakasu_ref: $bakasu_ref, susfs_ref: $susfs_ref}' \
        > "$DIST_DIR/build-info.json"
    sha256sum "$ZIP" > "$DIST_DIR/sha256sums.txt"
}

main() {
    prepare_anykernel
    package_zip
    write_build_info
    log "package: $ZIP"
}

main "$@"
