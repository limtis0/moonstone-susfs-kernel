#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$SCRIPT_DIR/lib/common.sh"

ROOT_DIR="$(repository_root)"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/work}"
KERNEL_DIR="$WORK_DIR/kernel"
BAKASU_DIR="$WORK_DIR/bakasu"
BACKPORT_DIR="${BACKPORT_DIR:-$WORK_DIR/susfs-backport}"
WIREGUARD_DIR="$WORK_DIR/wireguard"
USB_RECOVER_PATCH="$ROOT_DIR/patches/kernel/usb-peripheral-reconcile.patch"
CHARGE_LIMIT_PATCH="$ROOT_DIR/patches/kernel/charge-limit.patch"
PINS="$ROOT_DIR/pins.env"

SUSFS_HOOK_SITES=(
    "kernel/sys.c:ksu_handle_setresuid"
    "fs/exec.c:ksu_handle_execveat"
    "fs/open.c:ksu_handle_faccessat"
    "fs/read_write.c:ksu_handle_sys_read"
    "fs/stat.c:ksu_handle_stat"
    "fs/stat.c:ksu_handle_vfs_fstat"
    "kernel/reboot.c:ksu_handle_sys_reboot"
    "drivers/input/input.c:ksu_handle_input_handle_event"
)

load_pins() {
    require_file "$PINS"
    . "$PINS"
    [ -n "${SUSFS_BACKPORT_SHA:-}" ] || die "SUSFS_BACKPORT_SHA is not pinned"
    [ -n "${WIREGUARD_SHA:-}" ] || die "WIREGUARD_SHA is not pinned"
}

require_integration_inputs() {
    require_command git
    require_command patch
    require_directory "$KERNEL_DIR"
    require_directory "$BAKASU_DIR"
    require_directory "$WIREGUARD_DIR"
    require_file "$USB_RECOVER_PATCH"
    require_file "$CHARGE_LIMIT_PATCH"
}

reset_kernel_tree() {
    git -C "$KERNEL_DIR" reset --hard --quiet
    git -C "$KERNEL_DIR" clean -ffdxq
}

install_kernelsu_tree() {
    rm -rf "$KERNEL_DIR/KernelSU"
    git clone -q --no-hardlinks "$BAKASU_DIR" "$KERNEL_DIR/KernelSU"
    git -C "$KERNEL_DIR/KernelSU" checkout -q --detach "$BAKASU_SHA"
}

link_kernelsu_driver() {
    rm -f "$KERNEL_DIR/drivers/kernelsu"
    ln -s ../KernelSU/kernel "$KERNEL_DIR/drivers/kernelsu"
}

add_kernelsu_makefile_entry() {
    local makefile="$KERNEL_DIR/drivers/Makefile"
    grep -q 'kernelsu/' "$makefile" && return 0
    printf "\nobj-\$(CONFIG_KSU) += kernelsu/\n" >>"$makefile"
}

add_kernelsu_kconfig_source() {
    local kconfig="$KERNEL_DIR/drivers/Kconfig"
    local temporary="$kconfig.kernelsu"
    grep -q 'drivers/kernelsu/Kconfig' "$kconfig" && return 0
    awk 'BEGIN { inserted = 0 }
        /^endmenu$/ && !inserted { print "source \"drivers/kernelsu/Kconfig\""; inserted = 1 }
        { print }' "$kconfig" >"$temporary"
    mv "$temporary" "$kconfig"
    grep -q 'drivers/kernelsu/Kconfig' "$kconfig"
}

wire_kernelsu_driver() {
    link_kernelsu_driver
    add_kernelsu_makefile_entry
    add_kernelsu_kconfig_source
}

install_wireguard_tree() {
    rm -rf "$KERNEL_DIR/drivers/net/wireguard"
    cp -R "$WIREGUARD_DIR/src" "$KERNEL_DIR/drivers/net/wireguard"
}

add_wireguard_makefile_entry() {
    local makefile="$KERNEL_DIR/drivers/net/Makefile"
    grep -q "obj-\$(CONFIG_WIREGUARD) += wireguard/" "$makefile" && return 0
    printf "\nobj-\$(CONFIG_WIREGUARD) += wireguard/\n" >>"$makefile"
}

add_wireguard_kconfig_source() {
    local kconfig="$KERNEL_DIR/drivers/net/Kconfig"
    grep -q 'source "drivers/net/wireguard/Kconfig"' "$kconfig" && return 0
    printf '\nsource "drivers/net/wireguard/Kconfig"\n' >>"$kconfig"
}

wire_wireguard_driver() {
    install_wireguard_tree
    add_wireguard_makefile_entry
    add_wireguard_kconfig_source
}

apply_usb_recover() {
    local output
    if ! output="$(cd "$KERNEL_DIR" && patch --batch --forward -p1 <"$USB_RECOVER_PATCH" 2>&1)"; then
        printf '%s\n' "$output" >&2
        die "failed to apply $USB_RECOVER_PATCH"
    fi
}

apply_charge_limit() {
    local output
    if ! output="$(cd "$KERNEL_DIR" && patch --batch --forward -p1 <"$CHARGE_LIMIT_PATCH" 2>&1)"; then
        printf '%s\n' "$output" >&2
        die "failed to apply $CHARGE_LIMIT_PATCH"
    fi
}

assert_backport_clean() {
    local dirty
    dirty="$(git -C "$BACKPORT_DIR" status --porcelain)"
    [ -z "$dirty" ] || die "backport checkout is dirty: $dirty"
}

ensure_backport_checkout() {
    if [ -f "$BACKPORT_DIR/scripts/apply.sh" ]; then
        local head
        head="$(git -C "$BACKPORT_DIR" rev-parse HEAD)"
        [ "$head" = "$SUSFS_BACKPORT_SHA" ] || die "backport checkout is $head, pinned is $SUSFS_BACKPORT_SHA"
        assert_backport_clean
        return 0
    fi
    "$SCRIPT_DIR/fetch-susfs-backport.sh" "$BACKPORT_DIR"
}

apply_backport_series() {
    "$BACKPORT_DIR/scripts/apply.sh" "$KERNEL_DIR"
}

assert_no_rejects() {
    local rejects
    rejects="$(cd "$KERNEL_DIR" && find . -name '*.rej' -print)"
    [ -z "$rejects" ] || die "patch rejects: $rejects"
}

assert_susfs_sources() {
    require_file "$KERNEL_DIR/fs/susfs.c"
    require_file "$KERNEL_DIR/include/linux/susfs.h"
    require_file "$KERNEL_DIR/include/linux/susfs_def.h"
    grep -q 'SUSFS_VERSION "v2.4.0"' "$KERNEL_DIR/include/linux/susfs.h" ||
        die "susfs.h is not 2.4.0"
    grep -q 'susfs_add_sus_map' "$KERNEL_DIR/fs/susfs.c" ||
        die "susfs.c lacks the sus_map command"
    grep -q "obj-\$(CONFIG_KSU_SUSFS) += susfs.o" "$KERNEL_DIR/fs/Makefile" ||
        die "fs/Makefile lacks the susfs object rule"
}

assert_ksu_wiring() {
    grep -q "obj-\$(CONFIG_KSU) += kernelsu/" "$KERNEL_DIR/drivers/Makefile" ||
        die "drivers/Makefile lacks the kernelsu object"
    grep -q 'source "drivers/kernelsu/Kconfig"' "$KERNEL_DIR/drivers/Kconfig" ||
        die "drivers/Kconfig lacks the kernelsu source line"
    [ -e "$KERNEL_DIR/drivers/kernelsu/Kbuild" ] ||
        die "drivers/kernelsu does not resolve to the KernelSU tree"
}

assert_wireguard_wiring() {
    require_file "$KERNEL_DIR/drivers/net/wireguard/Kbuild"
    require_file "$KERNEL_DIR/drivers/net/wireguard/Kconfig"
    grep -q "obj-\$(CONFIG_WIREGUARD) += wireguard/" "$KERNEL_DIR/drivers/net/Makefile" ||
        die "drivers/net/Makefile lacks the wireguard object"
    grep -q 'source "drivers/net/wireguard/Kconfig"' "$KERNEL_DIR/drivers/net/Kconfig" ||
        die "drivers/net/Kconfig lacks the wireguard source line"
}

assert_ksu_hook_sites() {
    local site file symbol
    for site in "${SUSFS_HOOK_SITES[@]}"; do
        file="${site%%:*}"
        symbol="${site##*:}"
        grep -q "$symbol" "$KERNEL_DIR/$file" || die "missing hook site $symbol in $file"
    done
}

main() {
    load_pins
    require_integration_inputs
    ensure_backport_checkout
    reset_kernel_tree
    install_kernelsu_tree
    wire_kernelsu_driver
    apply_usb_recover
    apply_charge_limit
    apply_backport_series
    assert_no_rejects
    wire_wireguard_driver
    assert_susfs_sources
    assert_ksu_wiring
    assert_ksu_hook_sites
    assert_wireguard_wiring
    log_info "integration complete"
}

main "$@"
