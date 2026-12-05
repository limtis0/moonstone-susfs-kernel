#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/work}"
KERNEL_DIR="$WORK_DIR/kernel"
BAKASU_DIR="$WORK_DIR/bakasu"
SUSFS_DIR="$WORK_DIR/susfs"

log() {
    printf '%s\n' "$*"
}

fail() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

install_bakasu() {
    local setup="$BAKASU_DIR/kernel/setup.sh"
    [ -f "$setup" ] || fail "missing $setup"
    rm -rf "$KERNEL_DIR/KernelSU" "$KERNEL_DIR/common/KernelSU"
    rm -f "$KERNEL_DIR/drivers/kernelsu" "$KERNEL_DIR/common/drivers/kernelsu"
    if [ -n "${BAKASU_REF:-}" ]; then
        (cd "$KERNEL_DIR" && sh "$setup" "$BAKASU_REF")
    else
        (cd "$KERNEL_DIR" && sh "$setup")
    fi
}

copy_susfs_sources() {
    cp -a "$SUSFS_DIR/kernel_patches/fs/." "$KERNEL_DIR/fs/"
    cp -a "$SUSFS_DIR/kernel_patches/include/linux/." "$KERNEL_DIR/include/linux/"
}

apply_susfs_kernel_patch() {
    local patch="$SUSFS_DIR/kernel_patches/50_add_susfs_in_kernel-5.4.patch"
    local port="$ROOT_DIR/patches/susfs-5.4.283-port.patch"
    local rejects
    local expected
    [ -f "$patch" ] || fail "missing $patch"
    (cd "$KERNEL_DIR" && patch --batch --forward -p1 < "$patch") || true
    rejects="$(find "$KERNEL_DIR" -name '*.rej' | sed "s|$KERNEL_DIR/||" | sort)"
    if [ -n "$rejects" ]; then
        [ -f "$port" ] || fail "missing $port"
        expected="$(printf '%s\n' fs/proc/bootconfig.c.rej fs/proc/fd.c.rej fs/proc/task_mmu.c.rej include/linux/mount.h.rej | sort)"
        [ "$rejects" = "$expected" ] || fail "unexpected rejects: $rejects"
        (cd "$KERNEL_DIR" && patch --batch --forward -p1 < "$port") || fail "susfs port patch failed"
        find "$KERNEL_DIR" -name '*.rej' -delete
    fi
    [ -f "$KERNEL_DIR/fs/susfs.c" ] || fail "missing fs/susfs.c"
    [ -f "$KERNEL_DIR/include/linux/susfs.h" ] || fail "missing include/linux/susfs.h"
    grep -q 'susfs_mnt_id_backup' "$KERNEL_DIR/include/linux/mount.h" || fail "mount.h port missing"
    grep -q 'susfs_def.h' "$KERNEL_DIR/fs/proc/task_mmu.c" || fail "task_mmu port missing"
    grep -q 'DEFAULT_SUS_MNT_ID' "$KERNEL_DIR/fs/proc/fd.c" || fail "fd.c port missing"
}

main() {
    install_bakasu
    copy_susfs_sources
    apply_susfs_kernel_patch
    log "integration complete"
}

main "$@"
