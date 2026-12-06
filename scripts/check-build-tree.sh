#!/usr/bin/env bash
set -euo pipefail

KERNEL_DIR="${1:?kernel tree}"
SOURCE_REPO="${2:?source git repo}"

manifest_missing() {
    comm -23 \
        <(git -C "$SOURCE_REPO" ls-tree -r --name-only HEAD | LC_ALL=C sort) \
        <(cd "$KERNEL_DIR" && find . \( -type f -o -type l \) -print | sed 's|^\./||' | LC_ALL=C sort)
}

restore_missing() {
    local paths
    paths="$(manifest_missing)"
    [ -n "$paths" ] || return 0
    printf '%s\n' "$paths" | while IFS= read -r path; do
        git -C "$SOURCE_REPO" archive HEAD -- "$path" | tar -x -C "$KERNEL_DIR"
    done
}

symbol_coverage() {
    local kernel_src="$1"
    local ksu_src="$2"
    local missing=0
    local name
    while IFS= read -r name; do
        [ -n "$name" ] || continue
        if ! grep -rq "\b${name}\b" "$kernel_src/fs" "$kernel_src/include/linux" "$kernel_src/drivers" 2>/dev/null; then
            printf 'missing susfs function: %s\n' "$name" >&2
            missing=$((missing + 1))
        fi
    done < <(grep -rhoP '(?<![A-Za-z0-9_])susfs_[a-z_]+' "$ksu_src" --include='*.c' --include='*.h' | sort -u)
    while IFS= read -r name; do
        [ -n "$name" ] || continue
        if ! grep -rq "\b${name}\b" "$kernel_src/include/linux" 2>/dev/null; then
            printf 'missing susfs command: %s\n' "$name" >&2
            missing=$((missing + 1))
        fi
    done < <(grep -rho "CMD_SUSFS_[A-Z_]*" "$ksu_src" --include='*.c' --include='*.h' | sort -u)
    [ "$missing" -eq 0 ]
}

restore_missing

if ! manifest_missing | grep -q .; then
    printf 'tree manifest complete\n'
else
    printf 'tree manifest incomplete\n' >&2
    manifest_missing >&2
    exit 1
fi

if [ ! -e "$KERNEL_DIR/drivers/kernelsu/Kbuild" ] && [ ! -e "$KERNEL_DIR/drivers/kernelsu/Makefile" ]; then
    printf 'drivers/kernelsu does not resolve to a KernelSU kernel tree\n' >&2
    exit 1
fi

if ! grep -q 'drivers/kernelsu/Kconfig' "$KERNEL_DIR/drivers/Kconfig"; then
    printf 'drivers/Kconfig does not source the KernelSU Kconfig\n' >&2
    exit 1
fi

if symbol_coverage "$KERNEL_DIR" "$KERNEL_DIR/KernelSU/kernel"; then
    printf 'susfs symbol coverage complete\n'
else
    exit 1
fi
