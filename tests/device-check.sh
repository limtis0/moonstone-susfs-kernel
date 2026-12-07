#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
FRAGMENT="${SUSFS_FRAGMENT:-$REPO_ROOT/configs/moonstone_susfs.fragment}"
ADB="${ADB:-adb}"
KSU_SUSFS="${KSU_SUSFS:-/data/local/tmp/ksu_susfs}"
EXPECTED_VERSION="${EXPECTED_SUSFS_VERSION:-v2.4.0}"
REMOTE_DIR="/data/local/tmp"
SUS_PATH_DIR="$REMOTE_DIR/moonstone-device-check-sus-path"
CMDLINE_FILE="$REMOTE_DIR/moonstone-device-check-cmdline"
CMDLINE_MARKER="MOONSTONE_DEVICE_CHECK_CMDLINE"
TMP_DIR="$(mktemp -d)"
PASS=0
FAIL=0
SKIP=0
ROOT_ACQUIRED=0
DEVICE_READY=0
DEVICE_SERIAL=""
APP_SU=""

pass() {
    PASS=$((PASS + 1))
    printf 'ok %s\n' "$*"
}

fail() {
    FAIL=$((FAIL + 1))
    printf 'FAIL %s\n' "$*"
}

skip() {
    SKIP=$((SKIP + 1))
    printf 'skip %s\n' "$*"
}

device_shell() {
    "$ADB" -s "$DEVICE_SERIAL" shell "$@" 2>&1
}

select_device() {
    local transports count
    transports="$("$ADB" devices 2>/dev/null | awk 'NR > 1 && $2 == "device" { print $1 }')" || true
    count="$(printf '%s\n' "$transports" | awk 'NF { total++ } END { print total + 0 }')"
    if [ "$count" -eq 1 ]; then
        DEVICE_SERIAL="$transports"
        return 0
    fi
    if [ "$count" -eq 0 ]; then
        fail "device" "no adb transport is in the device state"
    else
        fail "device" "$count adb transports are in the device state, connect exactly one"
    fi
    return 1
}

check_device_reachable() {
    if ! command -v "$ADB" >/dev/null 2>&1; then
        fail "device" "adb is not available: $ADB"
        return 0
    fi
    if ! select_device; then
        return 0
    fi
    DEVICE_READY=1
    local release slot
    release="$(device_shell uname -r || true)"
    slot="$(device_shell getprop ro.boot.slot_suffix || true)"
    if [ -z "$release" ]; then
        fail "device" "uname -r returned nothing"
        return 0
    fi
    pass "device" "kernel $release slot ${slot:-none}"
}

ensure_adb_root() {
    if [ "$DEVICE_READY" -ne 1 ]; then
        return 0
    fi
    local uid
    uid="$(device_shell id -u || true)"
    if [ "$uid" = "0" ]; then
        return 0
    fi
    ROOT_ACQUIRED=1
    "$ADB" -s "$DEVICE_SERIAL" root >/dev/null 2>&1 || true
    "$ADB" -s "$DEVICE_SERIAL" wait-for-device >/dev/null 2>&1 || true
    uid="$(device_shell id -u || true)"
    if [ "$uid" != "0" ]; then
        printf 'note root is unavailable, checks that need it may fail\n'
    fi
}

device_required() {
    if [ "$DEVICE_READY" -eq 1 ]; then
        return 0
    fi
    skip "$1" "device is not reachable"
    return 1
}

detect_app_su() {
    local uid
    uid="$(device_shell "su 10000 id -u" || true)"
    uid="${uid//$'\r'/}"
    if grep -qx "10000" <<<"$uid"; then
        APP_SU="su 10000 sh -c"
        return 0
    fi
    uid="$(device_shell "su 10000 -c 'id -u'" || true)"
    uid="${uid//$'\r'/}"
    if grep -qx "10000" <<<"$uid"; then
        APP_SU="su 10000 -c"
        return 0
    fi
    return 1
}

fragment_enabled_symbols() {
    grep -E '^CONFIG_KSU_SUSFS_[A-Z0-9_]+=[ym]$' "$FRAGMENT" | cut -d= -f1
}

cli_feature_name() {
    case "$1" in
        CONFIG_KSU_SUSFS_SUS_PATH | CONFIG_KSU_SUSFS_SUS_MOUNT | CONFIG_KSU_SUSFS_SUS_KSTAT | CONFIG_KSU_SUSFS_SUS_MAP | CONFIG_KSU_SUSFS_SUS_OVERLAYFS | CONFIG_KSU_SUSFS_OPEN_REDIRECT | CONFIG_KSU_SUSFS_SPOOF_UNAME | CONFIG_KSU_SUSFS_ENABLE_LOG | CONFIG_KSU_SUSFS_HIDE_KSU_SUSFS_SYMBOLS | CONFIG_KSU_SUSFS_SPOOF_CMDLINE_OR_BOOTCONFIG | CONFIG_KSU_SUSFS_SUS_SU | CONFIG_KSU_SUSFS_HAS_MAGIC_MOUNT | CONFIG_KSU_SUSFS_TRY_UMOUNT | CONFIG_KSU_SUSFS_AUTO_ADD_SUS_KSU_DEFAULT_MOUNT | CONFIG_KSU_SUSFS_AUTO_ADD_SUS_BIND_MOUNT | CONFIG_KSU_SUSFS_AUTO_ADD_TRY_UMOUNT_FOR_BIND_MOUNT | CONFIG_KSU_SUSFS_PRIORITY_UID_FILTER)
            printf '%s\n' "$1"
            ;;
        *)
            return 1
            ;;
    esac
}

check_kernel_version() {
    device_required "kernel-version" || return 0
    local version
    version="$(device_shell cat /proc/version || true)"
    if [ -z "$version" ]; then
        fail "kernel-version" "/proc/version is not readable"
        return 0
    fi
    if [[ "$version" == *"Linux version 5.4."* ]]; then
        pass "kernel-version" "$(printf '%.80s' "$version")"
    else
        fail "kernel-version" "not a 5.4 kernel: $(printf '%.80s' "$version")"
    fi
}

check_susfs_binary() {
    device_required "susfs-binary" || return 0
    if ! device_shell test -x "$KSU_SUSFS"; then
        fail "susfs-binary" "$KSU_SUSFS is missing or not executable"
        return 0
    fi
    local version
    version="$(device_shell "$KSU_SUSFS" show version || true)"
    if [ -z "$version" ]; then
        fail "susfs-binary" "$KSU_SUSFS show version returned nothing"
        return 0
    fi
    if [[ "$version" == *"$EXPECTED_VERSION"* ]]; then
        pass "susfs-binary" "$KSU_SUSFS reports $EXPECTED_VERSION"
    else
        fail "susfs-binary" "expected $EXPECTED_VERSION, got $(printf '%.80s' "$version")"
    fi
}

check_enabled_features() {
    device_required "susfs-features" || return 0
    if [ ! -f "$FRAGMENT" ]; then
        fail "susfs-features" "missing fragment $FRAGMENT"
        return 0
    fi
    local features symbol cli checked missing
    features="$(device_shell "$KSU_SUSFS" show enabled_features || true)"
    if [ -z "$features" ]; then
        fail "susfs-features" "show enabled_features returned nothing"
        return 0
    fi
    checked=0
    missing=""
    while IFS= read -r symbol; do
        [ -n "$symbol" ] || continue
        if ! cli="$(cli_feature_name "$symbol")"; then
            skip "susfs-features" "$symbol is not reported by the CLI"
            continue
        fi
        checked=$((checked + 1))
        if ! grep -qxF "$cli" <<<"$features"; then
            missing="$missing $cli"
        fi
    done < <(fragment_enabled_symbols || true)
    if [ -n "$missing" ]; then
        fail "susfs-features" "missing:$missing"
    else
        pass "susfs-features" "$checked fragment features are enabled"
    fi
}

check_kallsyms() {
    device_required "kallsyms" || return 0
    if ! device_shell test -r /proc/kallsyms; then
        fail "kallsyms" "/proc/kallsyms is not readable, run adb root"
        return 0
    fi
    local leaks status
    status=0
    leaks="$(device_shell "grep -E ' (ksu_|__ksu_|susfs_|ksud)' /proc/kallsyms")" || status=$?
    if [ "$status" -eq 0 ]; then
        local count detail
        count="$(printf '%s\n' "$leaks" | awk 'NF { total++ } END { print total + 0 }')"
        detail="$(printf '%s\n' "$leaks" | awk 'NF { print $3 }' | head -n 3 | tr '\n' ' ')"
        fail "kallsyms" "$count KSU or SUSFS names present, first: $detail"
    elif [ "$status" -eq 1 ]; then
        pass "kallsyms" "no KSU or SUSFS names in /proc/kallsyms"
    else
        fail "kallsyms" "cannot read /proc/kallsyms, grep status $status"
    fi
}

check_cmdline_spoof() {
    device_required "cmdline-spoof" || return 0
    local local_file cmdline bootconfig
    local_file="$TMP_DIR/fake-cmdline"
    printf '%s\n' "$CMDLINE_MARKER" >"$local_file"
    if ! "$ADB" -s "$DEVICE_SERIAL" push "$local_file" "$CMDLINE_FILE" >/dev/null 2>&1; then
        fail "cmdline-spoof" "cannot push $CMDLINE_FILE"
        return 0
    fi
    if ! device_shell "$KSU_SUSFS" set_cmdline_or_bootconfig "$CMDLINE_FILE"; then
        fail "cmdline-spoof" "$KSU_SUSFS set_cmdline_or_bootconfig failed"
        return 0
    fi
    cmdline="$(device_shell cat /proc/cmdline || true)"
    if [ "$cmdline" = "$CMDLINE_MARKER" ]; then
        pass "cmdline-spoof" "/proc/cmdline reports the written marker"
        printf 'note cmdline-spoof a reboot restores the real /proc/cmdline\n'
        return 0
    fi
    bootconfig="$(device_shell cat /proc/bootconfig || true)"
    if [ "$bootconfig" = "$CMDLINE_MARKER" ]; then
        pass "cmdline-spoof" "/proc/bootconfig reports the written marker, this is a GKI kernel"
        printf 'note cmdline-spoof a reboot restores the real cmdline and bootconfig\n'
        return 0
    fi
    fail "cmdline-spoof" "expected [$CMDLINE_MARKER], cmdline [$(printf '%.60s' "$cmdline")] bootconfig [$(printf '%.60s' "$bootconfig")]"
}

check_sus_path() {
    device_required "sus-path" || return 0
    if ! device_shell mkdir -p "$SUS_PATH_DIR"; then
        fail "sus-path" "cannot create $SUS_PATH_DIR"
        return 0
    fi
    if ! device_shell "$KSU_SUSFS" add_sus_path "$SUS_PATH_DIR"; then
        fail "sus-path" "add_sus_path failed for $SUS_PATH_DIR"
        return 0
    fi
    local features listing status
    features="$(device_shell "$KSU_SUSFS" show enabled_features || true)"
    if [ -z "$features" ]; then
        fail "sus-path" "show enabled_features stopped responding after add_sus_path"
        return 0
    fi
    if ! detect_app_su; then
        skip "sus-path" "$SUS_PATH_DIR was added, but su 10000 is unavailable so it was not checked from an app uid"
        printf 'note sus-path entries are runtime only and are gone after a reboot\n'
        return 0
    fi
    status=0
    listing="$(device_shell "$APP_SU \"ls -d $SUS_PATH_DIR\"")" || status=$?
    if [ "$status" -eq 0 ]; then
        fail "sus-path" "$SUS_PATH_DIR is still visible to uid 10000: $listing"
        return 0
    fi
    pass "sus-path" "$SUS_PATH_DIR added and hidden from uid 10000"
    printf 'note sus-path entries are runtime only and are gone after a reboot\n'
}

check_usb_transport() {
    device_required "usb-transport" || return 0
    local listing line
    listing="$("$ADB" devices -l 2>/dev/null || true)"
    line="$(printf '%s\n' "$listing" | awk -v serial="$DEVICE_SERIAL" '$1 == serial')"
    if [ -z "$line" ]; then
        fail "usb-transport" "$DEVICE_SERIAL is not listed by adb devices -l"
        return 0
    fi
    if [[ "$line" == *"usb:"* ]]; then
        pass "usb-transport" "the device is connected over USB"
    elif [[ "$line" == *"tcp:"* ]]; then
        skip "usb-transport" "only a TCP transport is connected"
    else
        fail "usb-transport" "no usb or tcp transport in: $(printf '%.80s' "$line")"
    fi
}

cleanup() {
    if [ -n "$DEVICE_SERIAL" ]; then
        "$ADB" -s "$DEVICE_SERIAL" shell "rm -rf '$SUS_PATH_DIR' '$CMDLINE_FILE'" >/dev/null 2>&1 || true
    fi
    if [ "$ROOT_ACQUIRED" -eq 1 ] && [ -n "$DEVICE_SERIAL" ]; then
        "$ADB" -s "$DEVICE_SERIAL" unroot >/dev/null 2>&1 || true
    fi
    rm -rf "$TMP_DIR"
}

main() {
    trap cleanup EXIT
    check_device_reachable
    ensure_adb_root
    check_kernel_version
    check_susfs_binary
    check_enabled_features
    check_kallsyms
    check_cmdline_spoof
    check_sus_path
    check_usb_transport
    printf '\n%d passed, %d failed, %d skipped\n' "$PASS" "$FAIL" "$SKIP"
    [ "$FAIL" -eq 0 ]
}

main "$@"
