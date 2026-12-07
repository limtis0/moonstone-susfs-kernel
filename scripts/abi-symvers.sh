#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$SCRIPT_DIR/lib/common.sh"

ROOT_DIR="$(repository_root)"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/work}"
OUT_DIR="${OUT_DIR:-$WORK_DIR/out}"
MANIFEST="${VENDOR_SYMVERS_MANIFEST:-$ROOT_DIR/configs/vendor-symvers.json}"
SYMVERS="${MODULE_SYMVERS:-$OUT_DIR/Module.symvers}"
MIN_MATCHED="${ABI_MIN_MATCHED:-0}"
STRICT="${ABI_STRICT:-0}"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

count_manifest_symbols() {
    jq -r '.symbols | length' "$MANIFEST"
}

write_sorted_manifest() {
    jq -r '.symbols | to_entries[] | "\(.key) \(.value)"' "$MANIFEST" | LC_ALL=C sort >"$TMP_DIR/manifest"
}

write_sorted_built_symbols() {
    awk '$1 ~ /^0x/ { print $2, $1 }' "$SYMVERS" | LC_ALL=C sort >"$TMP_DIR/built"
}

join_manifest_with_built() {
    LC_ALL=C join "$TMP_DIR/manifest" "$TMP_DIR/built" >"$TMP_DIR/joined"
}

count_crc_matches() {
    awk '$2 == $3 { count++ } END { print count + 0 }' "$TMP_DIR/joined"
}

count_crc_mismatches() {
    awk '$2 != $3 { count++ } END { print count + 0 }' "$TMP_DIR/joined"
}

report_crc_mismatches() {
    awk '$2 != $3 { print "crc mismatch: " $1 " vendor=" $2 " build=" $3 }' "$TMP_DIR/joined" >&2
}

assert_minimum_matches() {
    local matched="$1"
    if [ "$matched" -lt "$MIN_MATCHED" ]; then
        die "only $matched vendor symbols matched, need at least $MIN_MATCHED"
    fi
}

main() {
    require_command jq
    require_command awk
    require_command join
    require_file "$MANIFEST"
    require_file "$SYMVERS"
    local manifest_count
    local matched
    local mismatched
    local missing
    manifest_count="$(count_manifest_symbols)"
    write_sorted_manifest
    write_sorted_built_symbols
    join_manifest_with_built
    matched="$(count_crc_matches)"
    mismatched="$(count_crc_mismatches)"
    missing=$((manifest_count - matched - mismatched))
    if [ "$mismatched" -gt 0 ]; then
        report_crc_mismatches
    fi
    if [ "$STRICT" = "1" ]; then
        assert_minimum_matches "$matched"
        [ "$mismatched" -eq 0 ] || die "$mismatched vendor symbol CRC mismatches"
    fi
    log_info "vendor crc report: $matched matched, $mismatched mismatched, $missing missing, $manifest_count total"
}

main "$@"
