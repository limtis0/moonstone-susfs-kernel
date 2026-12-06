#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

. "$ROOT_DIR/pins.env"

KERNEL_DIR="${KERNEL_DIR:-$ROOT_DIR/work/kernel}"
BACKPORT_DIR="${BACKPORT_DIR:-$ROOT_DIR/work/susfs-backport}"
DEST="${1:-$ROOT_DIR/work/assembled}"

[ -d "$KERNEL_DIR/.git" ] || { echo "missing kernel repo: $KERNEL_DIR" >&2; exit 1; }
[ -f "$BACKPORT_DIR/scripts/apply.sh" ] || { echo "missing backport: $BACKPORT_DIR" >&2; exit 1; }

rm -rf "$DEST"
mkdir -p "$DEST"
git -C "$KERNEL_DIR" archive HEAD | tar -x -C "$DEST"
"$BACKPORT_DIR/scripts/apply.sh" "$DEST"
