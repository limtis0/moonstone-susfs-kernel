#!/usr/bin/env bash
set -euo pipefail

KERNEL_DIR="${1:?kernel tree}"
SOURCE_REPO="${2:?source git repo}"

missing_manifest_paths() {
    comm -23 \
        <(git -C "$SOURCE_REPO" ls-tree -r --name-only HEAD | LC_ALL=C sort) \
        <(cd "$KERNEL_DIR" && find . \( -type f -o -type l \) -print | sed 's|^\./||' | LC_ALL=C sort)
}

restore_missing_paths() {
    local paths
    paths="$(missing_manifest_paths)"
    [ -n "$paths" ] || return 0
    printf '%s\n' "$paths" | while IFS= read -r path; do
        git -C "$SOURCE_REPO" archive HEAD -- "$path" | tar -x -C "$KERNEL_DIR"
    done
}

tree_manifest_is_incomplete() {
    missing_manifest_paths | grep -q .
}

report_missing_susfs_functions() {
    local kernel_src="$1"
    local ksu_src="$2"
    local missing_count=0
    local name
    while IFS= read -r name; do
        [ -n "$name" ] || continue
        if ! grep -rq "\b${name}\b" "$kernel_src/fs" "$kernel_src/include/linux" "$kernel_src/drivers" 2>/dev/null; then
            printf 'missing susfs function: %s\n' "$name" >&2
            missing_count=$((missing_count + 1))
        fi
    done < <(grep -rhoP '(?<![A-Za-z0-9_])susfs_[a-z_]+' "$ksu_src" --include='*.c' --include='*.h' | sort -u)
    [ "$missing_count" -eq 0 ]
}

report_missing_susfs_commands() {
    local kernel_src="$1"
    local ksu_src="$2"
    local missing_count=0
    local name
    while IFS= read -r name; do
        [ -n "$name" ] || continue
        if ! grep -rq "\b${name}\b" "$kernel_src/include/linux" 2>/dev/null; then
            printf 'missing susfs command: %s\n' "$name" >&2
            missing_count=$((missing_count + 1))
        fi
    done < <(grep -rho "CMD_SUSFS_[A-Z_]*" "$ksu_src" --include='*.c' --include='*.h' | sort -u)
    [ "$missing_count" -eq 0 ]
}

assert_tree_manifest_complete() {
    if ! tree_manifest_is_incomplete; then
        printf 'tree manifest complete\n'
        return 0
    fi
    printf 'tree manifest incomplete\n' >&2
    missing_manifest_paths >&2
    exit 1
}

assert_kernelsu_driver_present() {
    if [ ! -e "$KERNEL_DIR/drivers/kernelsu/Kbuild" ] && [ ! -e "$KERNEL_DIR/drivers/kernelsu/Makefile" ]; then
        printf 'drivers/kernelsu does not resolve to a KernelSU kernel tree\n' >&2
        exit 1
    fi
}

assert_kernelsu_kconfig_wired() {
    if ! grep -q 'drivers/kernelsu/Kconfig' "$KERNEL_DIR/drivers/Kconfig"; then
        printf 'drivers/Kconfig does not source the KernelSU Kconfig\n' >&2
        exit 1
    fi
}

assert_susfs_symbol_coverage() {
    local uncovered=0
    report_missing_susfs_functions "$KERNEL_DIR" "$KERNEL_DIR/KernelSU/kernel" || uncovered=1
    report_missing_susfs_commands "$KERNEL_DIR" "$KERNEL_DIR/KernelSU/kernel" || uncovered=1
    [ "$uncovered" -eq 0 ]
}

main() {
    restore_missing_paths
    assert_tree_manifest_complete
    assert_kernelsu_driver_present
    assert_kernelsu_kconfig_wired
    if assert_susfs_symbol_coverage; then
        printf 'susfs symbol coverage complete\n'
    else
        exit 1
    fi
}

main "$@"
