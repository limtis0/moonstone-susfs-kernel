#!/usr/bin/env bash

die() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

log_info() {
    printf '%s\n' "$*"
}

require_command() {
    command -v "$1" >/dev/null 2>&1 || die "missing command: $1"
}

require_file() {
    [ -f "$1" ] || die "missing file: $1"
}

require_directory() {
    [ -d "$1" ] || die "missing directory: $1"
}

require_executable() {
    if [ ! -f "$1" ] || [ ! -x "$1" ]; then
        die "not executable: $1"
    fi
}

repository_root() {
    cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd
}
