#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$SCRIPT_DIR/lib/common.sh"

ROOT_DIR="$(repository_root)"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/work}"
KERNEL_DIR="$WORK_DIR/kernel"
BAKASU_DIR="$WORK_DIR/bakasu"
SUSFS_DIR="$WORK_DIR/susfs"
EXPECTED_REJECTS_FILE="$ROOT_DIR/patches/expected-rejects.txt"
PORT_PATCH="$ROOT_DIR/patches/susfs-5.4.283-port.patch"
PINS="$ROOT_DIR/pins.env"

require_file "$PINS"
. "$PINS"
require_file "$EXPECTED_REJECTS_FILE"
EXPECTED_REJECTS=()
while IFS= read -r reject; do
    if [ -n "$reject" ]; then
        EXPECTED_REJECTS+=("$reject")
    fi
done <"$EXPECTED_REJECTS_FILE"
[ "${#EXPECTED_REJECTS[@]}" -gt 0 ] || die "empty expected rejects file: $EXPECTED_REJECTS_FILE"

relative_rejects() {
    (cd "$KERNEL_DIR" && find . -name '*.rej' -print | sed 's|^\./||' | LC_ALL=C sort)
}

install_bakasu() {
    local setup="$BAKASU_DIR/kernel/setup.sh"
    require_command git
    require_file "$setup"
    require_directory "$BAKASU_DIR"
    rm -rf "$KERNEL_DIR/KernelSU" "$KERNEL_DIR/common/KernelSU"
    if [ -L "$KERNEL_DIR/drivers/kernelsu" ]; then
        rm -f "$KERNEL_DIR/drivers/kernelsu"
    fi
    if [ -L "$KERNEL_DIR/common/drivers/kernelsu" ]; then
        rm -f "$KERNEL_DIR/common/drivers/kernelsu"
    fi
    git clone -q --no-hardlinks "$BAKASU_DIR" "$KERNEL_DIR/KernelSU"
    git -C "$KERNEL_DIR/KernelSU" checkout -q --detach "$BAKASU_SHA"
    (cd "$KERNEL_DIR" && sh "$setup" "$BAKASU_SHA")
}

copy_susfs_sources() {
    local fs_src="$SUSFS_DIR/kernel_patches/fs"
    local include_src="$SUSFS_DIR/kernel_patches/include/linux"
    require_directory "$fs_src"
    require_directory "$include_src"
    require_directory "$KERNEL_DIR/fs"
    require_directory "$KERNEL_DIR/include/linux"
    cp -a "$fs_src/." "$KERNEL_DIR/fs/"
    cp -a "$include_src/." "$KERNEL_DIR/include/linux/"
}

apply_upstream_patch() {
    local patch="$SUSFS_DIR/kernel_patches/50_add_susfs_in_kernel-5.4.patch"
    local status=0
    require_command patch
    require_file "$patch"
    (cd "$KERNEL_DIR" && patch --batch --forward -p1 <"$patch") || status=$?
    case "$status" in
        0 | 1) ;;
        *) die "upstream patch failed with status $status" ;;
    esac
}

assert_expected_rejects() {
    local expected
    local actual
    expected="$(printf '%s\n' "${EXPECTED_REJECTS[@]}" | LC_ALL=C sort)"
    actual="$(relative_rejects)"
    [ "$actual" = "$expected" ] || die "unexpected patch rejects: ${actual:-none}"
}

apply_port_patch() {
    [ -n "$(relative_rejects)" ] || return 0
    require_command patch
    require_file "$PORT_PATCH"
    (cd "$KERNEL_DIR" && patch --batch --forward -p1 <"$PORT_PATCH") || die "susfs port patch failed"
}

remove_expected_rejects() {
    local reject
    for reject in "${EXPECTED_REJECTS[@]}"; do
        rm -f "$KERNEL_DIR/$reject"
    done
}

assert_susfs_layout() {
    require_file "$KERNEL_DIR/fs/susfs.c"
    require_file "$KERNEL_DIR/include/linux/susfs.h"
    grep -q 'susfs_mnt_id_backup' "$KERNEL_DIR/include/linux/mount.h" || die "mount.h port is missing"
    grep -q 'susfs_def.h' "$KERNEL_DIR/fs/proc/task_mmu.c" || die "task_mmu.c port is missing"
    grep -q 'DEFAULT_SUS_MNT_ID' "$KERNEL_DIR/fs/proc/fd.c" || die "fd.c port is missing"
}

main() {
    install_bakasu
    copy_susfs_sources
    apply_upstream_patch
    if [ -n "$(relative_rejects)" ]; then
        assert_expected_rejects
    fi
    apply_port_patch
    remove_expected_rejects
    assert_susfs_layout
    log_info "integration complete"
}

main "$@"
