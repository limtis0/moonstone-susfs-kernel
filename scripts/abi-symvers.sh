#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$SCRIPT_DIR/lib/common.sh"

ROOT_DIR="$(repository_root)"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/work}"
OUT_DIR="${OUT_DIR:-$WORK_DIR/out}"
MANIFEST="${VENDOR_SYMVERS_MANIFEST:-$ROOT_DIR/configs/vendor-symvers.json}"
SYMVERS="${MODULE_SYMVERS:-$OUT_DIR/Module.symvers}"
MIN_MATCHED="${ABI_MIN_MATCHED:-100}"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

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
    manifest_count="$(jq -r '.symbols | length' "$MANIFEST")"
    jq -r '.symbols | to_entries[] | "\(.key) \(.value)"' "$MANIFEST" | LC_ALL=C sort >"$TMP_DIR/manifest"
    awk '$1 ~ /^0x/ { print $2, $1 }' "$SYMVERS" | LC_ALL=C sort >"$TMP_DIR/built"
    LC_ALL=C join "$TMP_DIR/manifest" "$TMP_DIR/built" >"$TMP_DIR/joined"
    matched="$(awk '$2 == $3 { count++ } END { print count + 0 }' "$TMP_DIR/joined")"
    mismatched="$(awk '$2 != $3 { count++ } END { print count + 0 }' "$TMP_DIR/joined")"
    missing=$((manifest_count - matched - mismatched))
    if [ "$mismatched" -gt 0 ]; then
        awk '$2 != $3 { print "crc mismatch: " $1 " vendor=" $2 " build=" $3 }' "$TMP_DIR/joined" >&2
        die "$mismatched vendor symbol CRC mismatches"
    fi
    if [ "$matched" -lt "$MIN_MATCHED" ]; then
        die "only $matched vendor symbols matched, need at least $MIN_MATCHED"
    fi
    log_info "vendor crc gate: $matched matched, $missing missing, $manifest_count total"
}

main "$@"
