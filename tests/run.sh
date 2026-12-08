#!/usr/bin/env bash
set -uo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PASS=0
FAIL=0
SKIP=0
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

source "$ROOT_DIR/scripts/lib/common.sh"
source "$ROOT_DIR/scripts/lib/config.sh"
source "$ROOT_DIR/scripts/abi-gate.sh"
set +e

pass() {
    PASS=$((PASS + 1))
    printf 'ok %s\n' "$1"
}

fail() {
    FAIL=$((FAIL + 1))
    printf 'not ok %s\n' "$1" >&2
}

skip() {
    SKIP=$((SKIP + 1))
    printf 'skip %s\n' "$1"
}

assert_eq() {
    local expected="$1"
    local actual="$2"
    local name="$3"
    if [ "$expected" = "$actual" ]; then
        pass "$name"
    else
        fail "$name (expected [$expected] got [$actual])"
    fi
}

assert_empty() {
    local actual="$1"
    local name="$2"
    assert_eq "" "$actual" "$name"
}

assert_contains() {
    local haystack="$1"
    local needle="$2"
    local name="$3"
    if [[ "$haystack" == *"$needle"* ]]; then
        pass "$name"
    else
        fail "$name (missing [$needle] in [$haystack])"
    fi
}

extract_kernel() {
    python3 - "$1" "$2" <<'PY'
import struct
import sys

data = open(sys.argv[1], "rb").read()
size = struct.unpack_from("<I", data, 8)[0]
open(sys.argv[2], "wb").write(data[4096:4096 + size])
PY
}

test_config_symbol() {
    assert_eq "CONFIG_KSU" "$(config_symbol "CONFIG_KSU=y")" "config_symbol reads an assignment"
    assert_eq "CONFIG_LOCALVERSION" "$(config_symbol "CONFIG_LOCALVERSION=\"-qgki\"")" "config_symbol reads a string assignment"
    assert_eq "CONFIG_FOO" "$(config_symbol "# CONFIG_FOO is not set")" "config_symbol reads a disabled symbol"
    if config_symbol "this is not a config line" >/dev/null 2>&1; then
        fail "config_symbol rejects a non-config line"
    else
        pass "config_symbol rejects a non-config line"
    fi
}

test_config_value_from_line() {
    assert_eq "y" "$(config_value_from_line "CONFIG_KSU=y")" "config_value_from_line reads y"
    assert_eq "n" "$(config_value_from_line "# CONFIG_FOO is not set")" "config_value_from_line maps not-set to n"
    assert_eq "-qgki" "$(config_value_from_line "CONFIG_LOCALVERSION=\"-qgki\"")" "config_value_from_line strips quotes"
    assert_eq "m" "$(config_value_from_line "CONFIG_MODULES=m")" "config_value_from_line reads m"
    assert_eq "0x1000" "$(config_value_from_line "CONFIG_FOO=0x1000")" "config_value_from_line reads hex"
    if config_value_from_line "not a config line" >/dev/null 2>&1; then
        fail "config_value_from_line rejects a non-config line"
    else
        pass "config_value_from_line rejects a non-config line"
    fi
}

test_config_value() {
    local config="$TMP_DIR/config"
    printf '%s\n' \
        'CONFIG_KSU=y' \
        'CONFIG_LOCALVERSION="-qgki"' \
        'CONFIG_MODULES=m' \
        '# CONFIG_FOO is not set' \
        '' >"$config"
    assert_eq "y" "$(config_value "$config" CONFIG_KSU)" "config_value reads an enabled symbol"
    assert_eq "\"-qgki\"" "$(config_value "$config" CONFIG_LOCALVERSION)" "config_value preserves a quoted string"
    assert_eq "m" "$(config_value "$config" CONFIG_MODULES)" "config_value reads a module"
    assert_eq "n" "$(config_value "$config" CONFIG_FOO)" "config_value maps not-set to n"
    assert_empty "$(config_value "$config" CONFIG_MISSING)" "config_value returns empty for an absent symbol"
    if (config_value "$TMP_DIR/missing" CONFIG_KSU) >/dev/null 2>&1; then
        fail "config_value fails on a missing file"
    else
        pass "config_value fails on a missing file"
    fi
}

test_verify_pins_mismatch() {
    local fake_work="$TMP_DIR/work"
    local output
    local status
    mkdir -p "$fake_work/kernel"
    git -C "$fake_work/kernel" init -q
    git -C "$fake_work/kernel" config user.email "test@example.invalid"
    git -C "$fake_work/kernel" config user.name "test"
    git -C "$fake_work/kernel" config commit.gpgsign false
    printf '%s\n' "mismatch" >"$fake_work/kernel/file"
    git -C "$fake_work/kernel" add file
    git -C "$fake_work/kernel" commit -q -m "mismatch"
    output="$(WORK_DIR="$fake_work" "$ROOT_DIR/scripts/verify-pins.sh" 2>&1)"
    status=$?
    if [ "$status" -eq 0 ]; then
        fail "verify-pins rejects a mismatched kernel SHA"
    else
        pass "verify-pins rejects a mismatched kernel SHA"
        assert_contains "$output" "does not match pinned" "verify-pins reports the SHA mismatch"
    fi
}

test_abi_symvers() {
    local dir="$TMP_DIR/symvers"
    local output
    local status
    mkdir -p "$dir"
    printf '%s\n' '{"symbols":{"printk":"0x11111111","kmalloc":"0x22222222"}}' >"$dir/manifest.json"
    printf '%s\n' \
        '0x11111111 printk vmlinux EXPORT_SYMBOL' \
        '0x22222222 kmalloc vmlinux EXPORT_SYMBOL' >"$dir/Module.symvers"
    output="$(MODULE_SYMVERS="$dir/Module.symvers" VENDOR_SYMVERS_MANIFEST="$dir/manifest.json" ABI_MIN_MATCHED=2 "$ROOT_DIR/scripts/abi-symvers.sh" 2>&1)"
    status=$?
    if [ "$status" -eq 0 ]; then
        pass "abi-symvers accepts matching CRCs"
    else
        fail "abi-symvers accepts matching CRCs ($output)"
    fi
    printf '%s\n' '{"symbols":{"printk":"0x11111111","kmalloc":"0x33333333"}}' >"$dir/manifest.json"
    output="$(MODULE_SYMVERS="$dir/Module.symvers" VENDOR_SYMVERS_MANIFEST="$dir/manifest.json" ABI_MIN_MATCHED=2 "$ROOT_DIR/scripts/abi-symvers.sh" 2>&1)"
    status=$?
    if [ "$status" -eq 0 ]; then
        pass "abi-symvers reports a CRC mismatch and exits zero by default"
        assert_contains "$output" "crc mismatch" "abi-symvers reports the CRC mismatch"
        assert_contains "$output" "vendor crc report" "abi-symvers prints the CRC report"
    else
        fail "abi-symvers reports a CRC mismatch and exits zero by default ($output)"
    fi
    output="$(MODULE_SYMVERS="$dir/Module.symvers" VENDOR_SYMVERS_MANIFEST="$dir/manifest.json" ABI_MIN_MATCHED=2 ABI_STRICT=1 "$ROOT_DIR/scripts/abi-symvers.sh" 2>&1)"
    status=$?
    if [ "$status" -ne 0 ]; then
        pass "abi-symvers fails a CRC mismatch under ABI_STRICT=1"
        assert_contains "$output" "crc mismatch" "abi-symvers reports the strict CRC mismatch"
    else
        fail "abi-symvers fails a CRC mismatch under ABI_STRICT=1"
    fi
    printf '%s\n' '{"symbols":{"printk":"0x11111111"}}' >"$dir/manifest.json"
    output="$(MODULE_SYMVERS="$dir/Module.symvers" VENDOR_SYMVERS_MANIFEST="$dir/manifest.json" ABI_MIN_MATCHED=2 ABI_STRICT=1 "$ROOT_DIR/scripts/abi-symvers.sh" 2>&1)"
    status=$?
    if [ "$status" -ne 0 ]; then
        pass "abi-symvers enforces the minimum match count under ABI_STRICT=1"
    else
        fail "abi-symvers enforces the minimum match count under ABI_STRICT=1"
    fi
}

test_abi_baseline_pins() {
    local baseline="$ROOT_DIR/configs/abi-baseline.json"
    local kernel_sha
    local pinned
    kernel_sha="$(jq -r '.kernel_sha' "$baseline")"
    pinned="$(sed -n 's/^KERNEL_SHA=//p' "$ROOT_DIR/pins.env")"
    assert_eq "$pinned" "$kernel_sha" "abi-baseline kernel_sha matches pins.env KERNEL_SHA"
}

test_abi_gate_config() {
    local dir="$TMP_DIR/gate-config"
    local baseline="$dir/baseline.json"
    local config="$dir/.config"
    mkdir -p "$dir"
    printf '%s\n' '{"required_config":{"CONFIG_KSU":"y","CONFIG_SMP":"y","CONFIG_FOO":"n"}}' >"$baseline"
    printf '%s\n' 'CONFIG_KSU=y' 'CONFIG_SMP=y' '# CONFIG_FOO is not set' >"$config"
    BASELINE="$baseline"
    CONFIG="$config"
    if (check_config) >/dev/null 2>&1; then
        pass "abi-gate accepts the required config values"
    else
        fail "abi-gate accepts the required config values"
    fi
    printf '%s\n' 'CONFIG_KSU=y' '# CONFIG_SMP is not set' '# CONFIG_FOO is not set' >"$config"
    if (check_config) >/dev/null 2>&1; then
        fail "abi-gate rejects a missing required config value"
    else
        pass "abi-gate rejects a missing required config value"
    fi
}

test_abi_gate_release() {
    local image="$TMP_DIR/gate-Image"
    local baseline="$TMP_DIR/gate-baseline.json"
    printf '%s\n' 'Linux version %s (%s)' \
        'Linux version 5.4.283~positron (builder@host) #1 SMP preempt' \
        '5.4.283~positron SMP preempt mod_unload modversions aarch64' >"$image"
    printf '%s\n' '{"kernel_release":"5.4.283~positron"}' >"$baseline"
    IMAGE="$image"
    BASELINE="$baseline"
    assert_eq "5.4.283~positron" "$(image_release)" "abi-gate reads the image release, not the format string"
}

test_abi_gate_release_suffix() {
    local repo="$TMP_DIR/gate-repo"
    local short
    mkdir -p "$repo"
    git -C "$repo" init -q
    git -C "$repo" config user.email "test@example.invalid"
    git -C "$repo" config user.name "test"
    git -C "$repo" config commit.gpgsign false
    printf '%s\n' "release" >"$repo/file"
    git -C "$repo" add file
    git -C "$repo" commit -q -m "release"
    short="$(git -C "$repo" rev-parse --short=8 HEAD)"
    KERNEL_DIR="$repo"
    if release_matches "5.4.283~positron/$short" "5.4.283~positron"; then
        pass "abi-gate accepts a git suffix that names HEAD"
    else
        fail "abi-gate accepts a git suffix that names HEAD"
    fi
    if release_matches "5.4.283~positron/0000000" "5.4.283~positron"; then
        fail "abi-gate rejects a git suffix that does not name HEAD"
    else
        pass "abi-gate rejects a git suffix that does not name HEAD"
    fi
    if release_matches "5.4.283~positron" "5.4.283~positron"; then
        pass "abi-gate accepts the exact baseline release"
    else
        fail "abi-gate accepts the exact baseline release"
    fi
}

test_abi_gate_vermagic() {
    local dir="$TMP_DIR/gate-vermagic"
    local image="$dir/Image"
    local baseline="$dir/baseline.json"
    local out="$dir/out"
    mkdir -p "$out"
    IMAGE="$image"
    BASELINE="$baseline"
    OUT_DIR="$out"
    printf '%s\n' '{"kernel_release":"5.4.283~positron","vermagic":"5.4.283~positron SMP preempt mod_unload modversions aarch64"}' >"$baseline"
    printf '%s\n' '5.4.283~positron SMP preempt mod_unload modversions aarch64' >"$image"
    if (check_vermagic) >/dev/null 2>&1; then
        pass "abi-gate accepts the baseline image vermagic"
    else
        fail "abi-gate accepts the baseline image vermagic"
    fi
    printf '%s\n' '5.4.283~positron/0000000 SMP preempt mod_unload modversions aarch64' >"$image"
    if (check_vermagic) >/dev/null 2>&1; then
        fail "abi-gate rejects a git-suffixed image vermagic"
    else
        pass "abi-gate rejects a git-suffixed image vermagic"
    fi
}

test_fragment_options() {
    local fragment="$ROOT_DIR/configs/moonstone_susfs.fragment"
    local required=(
        "CONFIG_KSU=y"
        "CONFIG_KSU_SUSFS=y"
        "CONFIG_KSU_SUSFS_SUS_PATH=y"
        "CONFIG_KSU_SUSFS_SUS_MOUNT=y"
        "CONFIG_KSU_SUSFS_SUS_KSTAT=y"
        "CONFIG_KSU_SUSFS_SUS_MAP=y"
        "CONFIG_KSU_SUSFS_OPEN_REDIRECT=y"
        "CONFIG_KSU_SUSFS_SPOOF_UNAME=y"
        "CONFIG_KSU_SUSFS_HIDE_KSU_SUSFS_SYMBOLS=y"
        "CONFIG_KSU_SUSFS_SPOOF_CMDLINE_OR_BOOTCONFIG=y"
        "CONFIG_KSU_SUSFS_PRIORITY_UID_FILTER=y"
        "# CONFIG_KSU_SUSFS_ENABLE_LOG is not set"
    )
    local entry missing=""
    if [ ! -f "$fragment" ]; then
        fail "fragment exists at configs/moonstone_susfs.fragment"
        return 0
    fi
    for entry in "${required[@]}"; do
        if ! grep -qxF "$entry" "$fragment"; then
            missing="$missing [$entry]"
        fi
    done
    if [ -n "$missing" ]; then
        fail "fragment sets every production SUSFS option (missing:$missing)"
    else
        pass "fragment sets every production SUSFS option"
    fi
}

test_pins_env_shas() {
    local pins="$ROOT_DIR/pins.env"
    local key value count=0
    if [ ! -f "$pins" ]; then
        fail "pins.env exists"
        return 0
    fi
    while IFS='=' read -r key value; do
        case "$key" in
            *_SHA) ;;
            *) continue ;;
        esac
        count=$((count + 1))
        if [[ "$value" =~ ^[0-9a-f]{40}$ ]]; then
            pass "pins.env $key is a 40-character lowercase SHA"
        else
            fail "pins.env $key is not a 40-character lowercase SHA: [$value]"
        fi
    done < <(grep -E '^[A-Za-z0-9_]+_SHA=' "$pins" || true)
    if [ "$count" -eq 0 ]; then
        fail "pins.env has at least one *_SHA key"
    fi
    if ! grep -qE '^SUSFS_BACKPORT_SHA=' "$pins"; then
        fail "pins.env pins SUSFS_BACKPORT_SHA"
    fi
}

test_repack_boot_verify() {
    local template="$ROOT_DIR/work/boot-a-template.img"
    local kernel="$TMP_DIR/template-kernel.img"
    local out="$TMP_DIR/template-repacked.img"
    local output status
    if [ ! -f "$template" ]; then
        skip "repack-boot --verify round-trips the template (work/boot-a-template.img is absent)"
        return 0
    fi
    if ! extract_kernel "$template" "$kernel"; then
        fail "repack-boot --verify reads the template kernel"
        return 0
    fi
    status=0
    output="$(python3 "$ROOT_DIR/scripts/repack-boot.py" --template "$template" --kernel "$kernel" --out "$out" --verify 2>&1)" || status=$?
    if [ "$status" -ne 0 ]; then
        fail "repack-boot --verify round-trips the template ($output)"
        return 0
    fi
    if cmp -s "$template" "$out"; then
        pass "repack-boot --verify round-trips the template"
    else
        fail "repack-boot --verify output differs from the template"
    fi
}

main() {
    require_command git
    require_command python3
    require_command jq
    test_config_symbol
    test_config_value_from_line
    test_config_value
    test_verify_pins_mismatch
    test_abi_symvers
    test_abi_baseline_pins
    test_abi_gate_config
    test_abi_gate_release
    test_abi_gate_release_suffix
    test_abi_gate_vermagic
    test_fragment_options
    test_pins_env_shas
    test_repack_boot_verify
    printf '\n%d passed, %d failed, %d skipped\n' "$PASS" "$FAIL" "$SKIP"
    [ "$FAIL" -eq 0 ]
}

main "$@"
