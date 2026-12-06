#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

. "$ROOT_DIR/pins.env"

DEST="${1:-$ROOT_DIR/work/susfs-backport}"

rm -rf "$DEST"
git clone -q "$SUSFS_BACKPORT_REPO" "$DEST"
git -C "$DEST" checkout -q --detach "$SUSFS_BACKPORT_SHA"

printf '%s\n' "$(git -C "$DEST" rev-parse HEAD)"
