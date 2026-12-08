#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$SCRIPT_DIR/lib/common.sh"
. "$SCRIPT_DIR/lib/git.sh"
. "$SCRIPT_DIR/lib/integration.sh"

ROOT_DIR="$(repository_root)"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/work}"
KERNEL_DIR="${KERNEL_DIR:-$WORK_DIR/kernel}"
BAKASU_DIR="${BAKASU_DIR:-$WORK_DIR/bakasu}"
BACKPORT_DIR="${BACKPORT_DIR:-$WORK_DIR/susfs-backport}"
WIREGUARD_DIR="${WIREGUARD_DIR:-$WORK_DIR/wireguard}"
PATCHES_DIR="${PATCHES_DIR:-$ROOT_DIR/patches/kernel}"
PINS="${PINS:-$ROOT_DIR/pins.env}"

MODE=check
EXPECT=""

require_integration_inputs() {
    require_command git
    require_command tar
    require_command patch
    require_directory "$KERNEL_DIR"
    require_directory "$PATCHES_DIR"
}

require_create_inputs() {
    require_directory "$BAKASU_DIR"
    require_directory "$BACKPORT_DIR"
    require_directory "$WIREGUARD_DIR"
}

usage() {
    printf 'usage: %s [--check | --create [--expect SHA]]\n' "$0" >&2
}

parse_arguments() {
    while [ $# -gt 0 ]; do
        case "$1" in
            --check) MODE=check ;;
            --create) MODE=create ;;
            --expect)
                [ $# -ge 2 ] || {
                    usage
                    die "--expect needs a commit SHA"
                }
                EXPECT="$2"
                shift
                ;;
            --expect=*) EXPECT="${1#*=}" ;;
            *)
                usage
                die "unknown argument: $1"
                ;;
        esac
        shift
    done
    if [ -n "$EXPECT" ] && [ "$MODE" != create ]; then
        usage
        die "--expect belongs to --create"
    fi
}

main() {
    parse_arguments "$@"
    load_pins "$PINS"
    require_integration_inputs
    case "$MODE" in
        check)
            check_integration "$KERNEL_DIR" "$PATCHES_DIR"
            log_info "integration $KERNEL_SHA verified on base $KERNEL_BASE_SHA"
            ;;
        create)
            require_create_inputs
            create_integration "$KERNEL_DIR" "$PATCHES_DIR" "$BAKASU_DIR" "$BACKPORT_DIR" "$WIREGUARD_DIR" "$EXPECT"
            ;;
    esac
}

main "$@"
