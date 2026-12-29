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
source "$ROOT_DIR/scripts/lib/git.sh"
source "$ROOT_DIR/scripts/lib/integration.sh"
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

assert_exists() {
    local path="$1"
    local name="$2"
    if [ -e "$path" ]; then
        pass "$name"
    else
        fail "$name (missing $path)"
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

test_abi_gate_source_stamp() {
    local repo="$TMP_DIR/stamp-repo"
    local out="$TMP_DIR/stamp-out"
    local src="$TMP_DIR/stamp-src"
    local sha
    local tree
    mkdir -p "$repo" "$out" "$src"
    git -C "$repo" init -q
    git -C "$repo" config user.email "test@example.invalid"
    git -C "$repo" config user.name "test"
    git -C "$repo" config commit.gpgsign false
    printf '%s\n' "stamp" >"$repo/file"
    git -C "$repo" add file
    git -C "$repo" commit -q -m "stamp"
    sha="$(git -C "$repo" rev-parse HEAD)"
    tree="$(git -C "$repo" rev-parse 'HEAD^{tree}')"
    KERNEL_DIR="$repo"
    KERNEL_SHA="$sha"
    OUT_DIR="$out"
    SRC_DIR="$src"
    SOURCE_STAMP="$out/.moonstone-source"
    printf 'sha %s\ntree %s\nsrctree %s\n' "$sha" "$tree" "$src" >"$SOURCE_STAMP"
    if (check_source_stamp) >/dev/null 2>&1; then
        pass "abi-gate accepts a build stamp for the pinned commit"
    else
        fail "abi-gate accepts a build stamp for the pinned commit"
    fi
    KERNEL_SHA="0000000000000000000000000000000000000000"
    if (check_source_stamp) >/dev/null 2>&1; then
        fail "abi-gate rejects a build stamp from another commit"
    else
        pass "abi-gate rejects a build stamp from another commit"
    fi
    KERNEL_SHA="$sha"
    mkdir -p "$src/.git"
    if (check_source_stamp) >/dev/null 2>&1; then
        fail "abi-gate rejects a source tree that is a git checkout"
    else
        pass "abi-gate rejects a source tree that is a git checkout"
    fi
    rm -rf "$src/.git"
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
    if grep -qE '^KERNEL_BASE_SHA=[0-9a-f]{40}$' "$pins"; then
        pass "pins.env pins KERNEL_BASE_SHA"
    else
        fail "pins.env pins KERNEL_BASE_SHA"
    fi
    if grep -qE '^KERNEL_REF=.+$' "$pins"; then
        pass "pins.env names KERNEL_REF"
    else
        fail "pins.env names KERNEL_REF"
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

fixture_commit() {
    local repo="$1"
    local message="$2"
    git -C "$repo" add -A >/dev/null
    git -C "$repo" commit -q -m "$message"
}

fixture_init() {
    local repo="$1"
    git -C "$repo" init -q -b main
    git -C "$repo" config user.email "test@example.invalid"
    git -C "$repo" config user.name "test"
    git -C "$repo" config commit.gpgsign false
}

setup_kernel_fixture() {
    local repo="$1"
    mkdir -p "$repo/fs" "$repo/include/linux" "$repo/kernel" "$repo/drivers/net" "$repo/drivers/input"
    printf 'obj-y += core.o\n' >"$repo/fs/Makefile"
    printf 'struct kernel_header { int version; };\n' >"$repo/include/linux/kernel.h"
    printf 'version=1\n' >"$repo/patchable.txt"
    printf 'charge=0\n' >"$repo/charge.txt"
    printf 'glink=0\n' >"$repo/glink.txt"
    printf 'socinfo=0\n' >"$repo/socinfo.txt"
    printf 'pm=0\n' >"$repo/pm.txt"
    printf 'pinctrl=0\n' >"$repo/pinctrl.txt"
    printf 'timer=0\n' >"$repo/timer.txt"
    printf 'display=0\n' >"$repo/display.txt"
    printf 'endmenu\n' >"$repo/drivers/Kconfig"
    printf 'obj-y += net/\n' >"$repo/drivers/Makefile"
    printf 'endmenu\n' >"$repo/drivers/net/Kconfig"
    printf 'obj-y += ethernet/\n' >"$repo/drivers/net/Makefile"
    printf 'void ksu_handle_setresuid(void) {}\n' >"$repo/kernel/sys.c"
    printf 'void ksu_handle_sys_reboot(void) {}\n' >"$repo/kernel/reboot.c"
    printf 'void ksu_handle_execveat(void) {}\n' >"$repo/fs/exec.c"
    printf 'void ksu_handle_faccessat(void) {}\n' >"$repo/fs/open.c"
    printf 'void ksu_handle_sys_read(void) {}\n' >"$repo/fs/read_write.c"
    printf 'void ksu_handle_stat(void) {}\nvoid ksu_handle_vfs_fstat(void) {}\n' >"$repo/fs/stat.c"
    printf 'void ksu_handle_input_handle_event(void) {}\n' >"$repo/drivers/input/input.c"
    fixture_init "$repo"
    fixture_commit "$repo" base
    git -C "$repo" switch -q -c side
    printf 'side\n' >"$repo/side.txt"
    fixture_commit "$repo" side
    git -C "$repo" switch -q main
    printf 'main\n' >"$repo/main.txt"
    fixture_commit "$repo" main
    git -C "$repo" merge -q --no-ff -m "Merge side" side
}

setup_bakasu_fixture() {
    local repo="$1"
    mkdir -p "$repo/kernel/core"
    printf 'obj-y += core/\n' >"$repo/kernel/Kbuild"
    printf 'int ksu_init(void) { return 0; }\n' >"$repo/kernel/core/ksu.c"
    fixture_init "$repo"
    fixture_commit "$repo" bakasu
}

setup_wireguard_fixture() {
    local repo="$1"
    mkdir -p "$repo/src"
    printf 'obj-y += main.o\n' >"$repo/src/Kbuild"
    printf 'config WIREGUARD\n\ttristate "WireGuard"\n' >"$repo/src/Kconfig"
    printf 'int wireguard_init(void) { return 0; }\n' >"$repo/src/main.c"
    fixture_init "$repo"
    fixture_commit "$repo" wireguard
}

setup_backport_fixture() {
    local dir="$1"
    mkdir -p "$dir/scripts" "$dir/vendor/fs" "$dir/vendor/include/linux"
    cat >"$dir/scripts/apply.sh" <<'FIXTURE'
#!/usr/bin/env bash
set -euo pipefail
TREE="${1:?usage: apply.sh <kernel-tree>}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cp "$HERE/vendor/fs/susfs.c" "$TREE/fs/susfs.c"
cp "$HERE/vendor/include/linux/susfs.h" "$TREE/include/linux/susfs.h"
cp "$HERE/vendor/include/linux/susfs_def.h" "$TREE/include/linux/susfs_def.h"
printf "obj-\$(CONFIG_KSU_SUSFS) += susfs.o\n" >>"$TREE/fs/Makefile"
FIXTURE
    chmod +x "$dir/scripts/apply.sh"
    printf 'int susfs_add_sus_map(void) { return 0; }\n' >"$dir/vendor/fs/susfs.c"
    printf '#define SUSFS_VERSION "v2.4.0"\n' >"$dir/vendor/include/linux/susfs.h"
    printf '#define SUSFS_DEF 1\n' >"$dir/vendor/include/linux/susfs_def.h"
}

setup_patches_fixture() {
    local dir="$1"
    mkdir -p "$dir"
    cat >"$dir/usb-peripheral-reconcile.patch" <<'FIXTURE'
diff --git a/patchable.txt b/patchable.txt
--- a/patchable.txt
+++ b/patchable.txt
@@ -1 +1 @@
-version=1
+version=2
FIXTURE
    cat >"$dir/charge-limit.patch" <<'FIXTURE'
diff --git a/charge.txt b/charge.txt
--- a/charge.txt
+++ b/charge.txt
@@ -1 +1 @@
-charge=0
+charge=1
FIXTURE
    cat >"$dir/glink-tx-wakeup.patch" <<'FIXTURE'
diff --git a/glink.txt b/glink.txt
--- a/glink.txt
+++ b/glink.txt
@@ -1 +1 @@
-glink=0
+glink=1
FIXTURE
    cat >"$dir/socinfo-leak.patch" <<'FIXTURE'
diff --git a/socinfo.txt b/socinfo.txt
--- a/socinfo.txt
+++ b/socinfo.txt
@@ -1 +1 @@
-socinfo=0
+socinfo=1
FIXTURE
    cat >"$dir/pm-needs-force-resume.patch" <<'FIXTURE'
diff --git a/pm.txt b/pm.txt
--- a/pm.txt
+++ b/pm.txt
@@ -1 +1 @@
-pm=0
+pm=1
FIXTURE
    cat >"$dir/pinctrl-msm-brace.patch" <<'FIXTURE'
diff --git a/pinctrl.txt b/pinctrl.txt
--- a/pinctrl.txt
+++ b/pinctrl.txt
@@ -1 +1 @@
-pinctrl=0
+pinctrl=1
FIXTURE
    cat >"$dir/timer-delete-sync.patch" <<'FIXTURE'
diff --git a/timer.txt b/timer.txt
--- a/timer.txt
+++ b/timer.txt
@@ -1 +1 @@
-timer=0
+timer=1
FIXTURE
    cat >"$dir/display-brightness-readback.patch" <<'FIXTURE'
diff --git a/display.txt b/display.txt
--- a/display.txt
+++ b/display.txt
@@ -1 +1 @@
-display=0
+display=1
FIXTURE
}

write_fixture_pins() {
    local file="$1"
    local kernel_sha="$2"
    local base_sha="$3"
    {
        printf 'KERNEL_REPO=%s\n' "$FX_KERNEL"
        printf 'KERNEL_REF=main\n'
        printf 'KERNEL_SHA=%s\n' "$kernel_sha"
        printf 'KERNEL_BASE_SHA=%s\n' "$base_sha"
        printf 'BAKASU_REPO=%s\n' "$FX_BAKASU"
        printf 'BAKASU_REF=main\n'
        printf 'BAKASU_SHA=%s\n' "$FX_BAKASU_SHA"
        printf 'SUSFS_BACKPORT_REPO=%s\n' "$FX_BACKPORT"
        printf 'SUSFS_BACKPORT_REF=main\n'
        printf 'SUSFS_BACKPORT_SHA=%s\n' "$FX_BACKPORT_SHA"
        printf 'WIREGUARD_REPO=%s\n' "$FX_WIREGUARD"
        printf 'WIREGUARD_REF=main\n'
        printf 'WIREGUARD_SHA=%s\n' "$FX_WIREGUARD_SHA"
    } >"$file"
}

run_integrate() {
    PINS="$FX_PINS" \
        KERNEL_DIR="$FX_KERNEL" \
        PATCHES_DIR="$FX_PATCHES" \
        BAKASU_DIR="$FX_BAKASU" \
        BACKPORT_DIR="$FX_BACKPORT" \
        WIREGUARD_DIR="$FX_WIREGUARD" \
        "$ROOT_DIR/scripts/integrate.sh" "$@" 2>&1
}

test_assert_helpers() {
    local repo="$TMP_DIR/assert-repo"
    local merge
    local side
    setup_kernel_fixture "$repo"
    merge="$(git -C "$repo" rev-parse main)"
    side="$(git -C "$repo" rev-parse side)"
    if (assert_merge_commit "$repo" "$merge") >/dev/null 2>&1; then
        pass "assert_merge_commit accepts a two-parent merge"
    else
        fail "assert_merge_commit accepts a two-parent merge"
    fi
    if (assert_merge_commit "$repo" "$side") >/dev/null 2>&1; then
        fail "assert_merge_commit rejects a single-parent commit"
    else
        pass "assert_merge_commit rejects a single-parent commit"
    fi
    if (assert_parent "$repo" "$merge" "$side") >/dev/null 2>&1; then
        fail "assert_parent rejects a wrong parent"
    else
        pass "assert_parent rejects a wrong parent"
    fi
    if (assert_parent "$repo" "$merge" "$(git -C "$repo" rev-parse "$merge^")") >/dev/null 2>&1; then
        pass "assert_parent accepts the real parent"
    else
        fail "assert_parent accepts the real parent"
    fi
    git -C "$repo" tag -a moonstone-test-r1 -m "test tag" "$merge"
    if (assert_ref_target "$repo" moonstone-test-r1 "$merge") >/dev/null 2>&1; then
        pass "assert_ref_target accepts a tag that names the pin"
    else
        fail "assert_ref_target accepts a tag that names the pin"
    fi
    if (assert_ref_target "$repo" moonstone-test-r1 "$side") >/dev/null 2>&1; then
        fail "assert_ref_target rejects a tag on another commit"
    else
        pass "assert_ref_target rejects a tag on another commit"
    fi
}

test_integration_message() {
    local patches="$TMP_DIR/message-patches"
    local first
    local second
    local expected_hash
    setup_patches_fixture "$patches"
    KERNEL_BASE_SHA="1111111111111111111111111111111111111111"
    BAKASU_SHA="2222222222222222222222222222222222222222"
    SUSFS_BACKPORT_SHA="3333333333333333333333333333333333333333"
    WIREGUARD_SHA="4444444444444444444444444444444444444444"
    first="$(build_commit_message "$patches")"
    second="$(build_commit_message "$patches")"
    assert_eq "$first" "$second" "the integration message is deterministic"
    assert_contains "$first" "Moonstone-Integration: 1" "the integration message carries the marker"
    assert_contains "$first" "Base: $KERNEL_BASE_SHA" "the integration message names the base"
    assert_contains "$first" "BakaSU: $BAKASU_SHA" "the integration message names the BakaSU commit"
    assert_contains "$first" "SUSFS-Backport: $SUSFS_BACKPORT_SHA" "the integration message names the backport commit"
    assert_contains "$first" "WireGuard: $WIREGUARD_SHA" "the integration message names the WireGuard commit"
    expected_hash="$(sha256_file "$patches/charge-limit.patch")"
    assert_contains "$first" "Patch-SHA256: charge-limit.patch $expected_hash" "the integration message pins the patch bytes"
}

test_integration_lifecycle() {
    local fixture="$TMP_DIR/integration"
    local output
    local status
    local sha
    local message
    local side
    local backup="$TMP_DIR/charge-limit.patch.bak"
    FX_KERNEL="$fixture/kernel"
    FX_BAKASU="$fixture/bakasu"
    FX_WIREGUARD="$fixture/wireguard"
    FX_BACKPORT="$fixture/backport"
    FX_PATCHES="$fixture/patches/kernel"
    FX_PINS="$fixture/pins.env"
    setup_kernel_fixture "$FX_KERNEL"
    setup_bakasu_fixture "$FX_BAKASU"
    setup_wireguard_fixture "$FX_WIREGUARD"
    setup_backport_fixture "$FX_BACKPORT"
    setup_patches_fixture "$FX_PATCHES"
    FX_MERGE="$(git -C "$FX_KERNEL" rev-parse main)"
    FX_BAKASU_SHA="$(git -C "$FX_BAKASU" rev-parse HEAD)"
    FX_WIREGUARD_SHA="$(git -C "$FX_WIREGUARD" rev-parse HEAD)"
    FX_BACKPORT_SHA="5555555555555555555555555555555555555555"
    side="$(git -C "$FX_KERNEL" rev-parse side)"
    write_fixture_pins "$FX_PINS" "$FX_MERGE" "$FX_MERGE"

    output="$(run_integrate --create)"
    status=$?
    if [ "$status" -ne 0 ]; then
        fail "integrate --create builds the integration commit ($output)"
        return 0
    fi
    pass "integrate --create builds the integration commit"
    sha="$(git -C "$FX_KERNEL" rev-parse HEAD)"
    assert_eq "$(printf '%s' "$output" | cut -d' ' -f1)" "$sha" "integrate --create reports the commit it made"
    if [ "$sha" = "$FX_MERGE" ]; then
        fail "integrate --create commits on top of the base"
    else
        pass "integrate --create commits on top of the base"
    fi
    assert_eq "$FX_MERGE" "$(git -C "$FX_KERNEL" rev-parse 'HEAD^')" "the integration commit has one parent, the base"
    message="$(git -C "$FX_KERNEL" log -1 --format=%B "$sha")"
    assert_contains "$message" "Base: $FX_MERGE" "the integration commit records its base"
    assert_contains "$message" "Moonstone-Integration: 1" "the integration commit carries the marker"
    assert_eq "Moonstone Integration|integration@moonstone.invalid" \
        "$(git -C "$FX_KERNEL" log -1 --format='%an|%ae')" "the integration commit uses the fixed identity"
    assert_eq "$(git -C "$FX_KERNEL" log -1 --format=%ct "$FX_MERGE")" \
        "$(git -C "$FX_KERNEL" log -1 --format=%ct "$sha")" "the integration commit reuses the base commit date"
    assert_exists "$FX_KERNEL/drivers/kernelsu/Kbuild" "the BakaSU tree is vendored as files"
    assert_exists "$FX_KERNEL/drivers/kernelsu/PROVENANCE" "the vendored BakaSU tree carries its provenance"
    assert_exists "$FX_KERNEL/drivers/net/wireguard/Kbuild" "the WireGuard tree is vendored as files"
    assert_exists "$FX_KERNEL/fs/susfs.c" "the SUSFS backport ran"
    assert_eq "" "$(git -C "$FX_KERNEL" ls-tree -r "$sha" | awk '$1 == "160000" { print $4 }')" \
        "the integration tree records no gitlink"

    write_fixture_pins "$FX_PINS" "$sha" "$FX_MERGE"
    output="$(run_integrate --check)"
    status=$?
    if [ "$status" -eq 0 ]; then
        pass "integrate --check accepts the created commit"
    else
        fail "integrate --check accepts the created commit ($output)"
    fi

    printf 'dirty\n' >"$FX_KERNEL/untracked.txt"
    output="$(run_integrate --check)"
    status=$?
    rm -f "$FX_KERNEL/untracked.txt"
    if [ "$status" -ne 0 ]; then
        pass "integrate --check rejects a dirty tree"
        assert_contains "$output" "not clean" "integrate --check names the dirty tree"
    else
        fail "integrate --check rejects a dirty tree"
    fi

    write_fixture_pins "$FX_PINS" "$sha" "$side"
    output="$(run_integrate --check)"
    status=$?
    if [ "$status" -ne 0 ]; then
        pass "integrate --check rejects a wrong base"
        assert_contains "$output" "parent is" "integrate --check names the parent mismatch"
    else
        fail "integrate --check rejects a wrong base"
    fi
    write_fixture_pins "$FX_PINS" "$sha" "$FX_MERGE"

    cp "$FX_PATCHES/charge-limit.patch" "$backup"
    printf '\n' >>"$FX_PATCHES/charge-limit.patch"
    output="$(run_integrate --check)"
    status=$?
    cp "$backup" "$FX_PATCHES/charge-limit.patch"
    if [ "$status" -ne 0 ]; then
        pass "integrate --check rejects an edited patch"
        assert_contains "$output" "Patch-SHA256" "integrate --check names the patch hash mismatch"
    else
        fail "integrate --check rejects an edited patch"
    fi

    output="$(PINS="$FX_PINS" KERNEL_DIR="$FX_KERNEL" PATCHES_DIR="$FX_PATCHES" \
        BAKASU_DIR="$FX_BAKASU" BACKPORT_DIR="$FX_BACKPORT" WIREGUARD_DIR="$FX_WIREGUARD" \
        "$ROOT_DIR/scripts/integration-repro.sh" 2>&1)"
    status=$?
    if [ "$status" -eq 0 ]; then
        pass "integration-repro reproduces the pinned commit in a scratch worktree"
    else
        fail "integration-repro reproduces the pinned commit in a scratch worktree ($output)"
    fi

    output="$(run_integrate --create --expect 9999999999999999999999999999999999999999)"
    status=$?
    if [ "$status" -ne 0 ]; then
        pass "integrate --create --expect rejects a different commit"
        assert_contains "$output" "is not" "integrate --create --expect names the mismatch"
    else
        fail "integrate --create --expect rejects a different commit"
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
    test_abi_gate_source_stamp
    test_abi_gate_vermagic
    test_fragment_options
    test_pins_env_shas
    test_assert_helpers
    test_integration_message
    test_integration_lifecycle
    test_repack_boot_verify
    printf '\n%d passed, %d failed, %d skipped\n' "$PASS" "$FAIL" "$SKIP"
    [ "$FAIL" -eq 0 ]
}

main "$@"
