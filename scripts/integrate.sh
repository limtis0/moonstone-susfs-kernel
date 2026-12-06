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

EXPECTED_REJECTS=()

load_pins() {
    require_file "$PINS"
    . "$PINS"
}

load_expected_rejects() {
    local reject
    require_file "$EXPECTED_REJECTS_FILE"
    while IFS= read -r reject; do
        if [ -n "$reject" ]; then
            EXPECTED_REJECTS+=("$reject")
        fi
    done <"$EXPECTED_REJECTS_FILE"
    [ "${#EXPECTED_REJECTS[@]}" -gt 0 ] || die "empty expected rejects file: $EXPECTED_REJECTS_FILE"
}

list_relative_reject_files() {
    (cd "$KERNEL_DIR" && find . -name '*.rej' -print | sed 's|^\./||' | LC_ALL=C sort)
}

remove_existing_kernelsu() {
    rm -rf "$KERNEL_DIR/KernelSU" "$KERNEL_DIR/common/KernelSU"
    if [ -L "$KERNEL_DIR/drivers/kernelsu" ]; then
        rm -f "$KERNEL_DIR/drivers/kernelsu"
    fi
    if [ -L "$KERNEL_DIR/common/drivers/kernelsu" ]; then
        rm -f "$KERNEL_DIR/common/drivers/kernelsu"
    fi
}

clone_bakasu_checkout() {
    git clone -q --no-hardlinks "$BAKASU_DIR" "$KERNEL_DIR/KernelSU"
    git -C "$KERNEL_DIR/KernelSU" checkout -q --detach "$BAKASU_SHA"
}

run_bakasu_setup() {
    local setup_script="$1"
    (cd "$KERNEL_DIR" && sh "$setup_script" "$BAKASU_SHA")
}

install_bakasu() {
    local setup_script="$BAKASU_DIR/kernel/setup.sh"
    require_command git
    require_file "$setup_script"
    require_directory "$BAKASU_DIR"
    remove_existing_kernelsu
    clone_bakasu_checkout
    run_bakasu_setup "$setup_script"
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
    local patch_file="$SUSFS_DIR/kernel_patches/50_add_susfs_in_kernel-5.4.patch"
    local patch_status=0
    require_command patch
    require_file "$patch_file"
    (cd "$KERNEL_DIR" && patch --batch --forward -p1 <"$patch_file") || patch_status=$?
    case "$patch_status" in
        0 | 1) ;;
        *) die "upstream patch failed with status $patch_status" ;;
    esac
}

assert_expected_rejects() {
    local expected
    local actual
    expected="$(printf '%s\n' "${EXPECTED_REJECTS[@]}" | LC_ALL=C sort)"
    actual="$(list_relative_reject_files)"
    [ "$actual" = "$expected" ] || die "unexpected patch rejects: ${actual:-none}"
}

apply_port_patch() {
    [ -n "$(list_relative_reject_files)" ] || return 0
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

assert_susfs_files_present() {
    require_file "$KERNEL_DIR/fs/susfs.c"
    require_file "$KERNEL_DIR/include/linux/susfs.h"
}

assert_mount_header_port() {
    grep -q 'susfs_mnt_id_backup' "$KERNEL_DIR/include/linux/mount.h" || die "mount.h port is missing"
}

assert_task_mmu_port() {
    grep -q 'susfs_def.h' "$KERNEL_DIR/fs/proc/task_mmu.c" || die "task_mmu.c port is missing"
}

assert_fd_port() {
    grep -q 'DEFAULT_SUS_MNT_ID' "$KERNEL_DIR/fs/proc/fd.c" || die "fd.c port is missing"
}

assert_susfs_layout() {
    assert_susfs_files_present
    assert_mount_header_port
    assert_task_mmu_port
    assert_fd_port
}

main() {
    load_pins
    load_expected_rejects
    install_bakasu
    copy_susfs_sources
    apply_upstream_patch
    if [ -n "$(list_relative_reject_files)" ]; then
        assert_expected_rejects
    fi
    apply_port_patch
    remove_expected_rejects
    assert_susfs_layout
    log_info "integration complete"
}

main "$@"
