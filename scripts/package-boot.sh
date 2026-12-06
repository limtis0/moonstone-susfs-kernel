#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$SCRIPT_DIR/lib/common.sh"

ROOT_DIR="$(repository_root)"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/work}"
TEMPLATE="${TEMPLATE:-$WORK_DIR/boot-a-template.img}"
IMAGE="${1:?usage: package-boot.sh <Image> [output.img]}"
OUTPUT="${2:-$WORK_DIR/out-mono/boot-b1.img}"
SELF_CHECK_DIR="$(mktemp -d)"
trap 'rm -rf "$SELF_CHECK_DIR"' EXIT

extract_template_kernel() {
    python3 - "$1" "$2" <<'PY'
import struct
import sys

data = open(sys.argv[1], "rb").read()
size = struct.unpack_from("<I", data, 8)[0]
open(sys.argv[2], "wb").write(data[1580:1580 + size])
PY
}

verify_round_trip() {
    extract_template_kernel "$TEMPLATE" "$SELF_CHECK_DIR/kernel"
    "$SCRIPT_DIR/repack-boot.py" --template "$TEMPLATE" \
        --kernel "$SELF_CHECK_DIR/kernel" --out "$SELF_CHECK_DIR/boot.img" >/dev/null
    cmp -s "$TEMPLATE" "$SELF_CHECK_DIR/boot.img" ||
        die "repacking $TEMPLATE does not reproduce it byte for byte"
}

main() {
    require_command python3
    require_file "$TEMPLATE"
    require_file "$IMAGE"
    verify_round_trip
    "$SCRIPT_DIR/repack-boot.py" --template "$TEMPLATE" --kernel "$IMAGE" --out "$OUTPUT"
    shasum -a 256 "$OUTPUT"
}

main "$@"
