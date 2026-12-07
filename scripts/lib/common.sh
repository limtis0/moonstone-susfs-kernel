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

require_safe_destination() {
    local destination="${1:-}"
    local work_dir="${2:-}"
    local resolved
    local resolved_work
    local suffix=""
    [ -n "$destination" ] || die "refusing an empty destination"
    resolved="$destination"
    while [ ! -d "$resolved" ]; do
        suffix="/$(basename "$resolved")$suffix"
        resolved="$(dirname "$resolved")"
        [ "$resolved" = "/" ] && break
    done
    resolved="$(cd "$resolved" && pwd -P)$suffix"
    [ "$resolved" != "/" ] || die "refusing / as a destination"
    if [ -n "${HOME:-}" ] && [ -d "$HOME" ]; then
        [ "$resolved" != "$(cd "$HOME" && pwd -P)" ] || die "refusing the home directory as a destination"
    fi
    if [ -n "$work_dir" ]; then
        [ -d "$work_dir" ] || die "missing work directory: $work_dir"
        resolved_work="$(cd "$work_dir" && pwd -P)"
        case "$resolved" in
            "$resolved_work"/?*) ;;
            *) die "refusing a destination outside $work_dir: $destination" ;;
        esac
    fi
}

sha256_file() {
    local file="$1"
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$file" | cut -d' ' -f1
    else
        shasum -a 256 "$file" | cut -d' ' -f1
    fi
}

repository_root() {
    cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd
}
