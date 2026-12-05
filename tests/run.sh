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
    if [ "$status" -ne 0 ]; then
        pass "abi-symvers rejects a CRC mismatch"
        assert_contains "$output" "crc mismatch" "abi-symvers reports the CRC mismatch"
    else
        fail "abi-symvers rejects a CRC mismatch"
    fi
    printf '%s\n' '{"symbols":{"printk":"0x11111111"}}' >"$dir/manifest.json"
    output="$(MODULE_SYMVERS="$dir/Module.symvers" VENDOR_SYMVERS_MANIFEST="$dir/manifest.json" ABI_MIN_MATCHED=2 "$ROOT_DIR/scripts/abi-symvers.sh" 2>&1)"
    status=$?
    if [ "$status" -ne 0 ]; then
        pass "abi-symvers enforces the minimum match count"
    else
        fail "abi-symvers enforces the minimum match count"
    fi
}

main() {
    require_command git
    test_config_symbol
    test_config_value_from_line
    test_config_value
    test_verify_pins_mismatch
    test_abi_symvers
    printf '\n%d passed, %d failed, %d skipped\n' "$PASS" "$FAIL" "$SKIP"
    [ "$FAIL" -eq 0 ]
}

main "$@"
