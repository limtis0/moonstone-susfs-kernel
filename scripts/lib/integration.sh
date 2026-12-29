#!/usr/bin/env bash

PATCH_ORDER=(
    "usb-peripheral-reconcile.patch"
    "charge-limit.patch"
    "glink-tx-wakeup.patch"
    "socinfo-leak.patch"
    "pm-needs-force-resume.patch"
    "pinctrl-msm-brace.patch"
    "timer-delete-sync.patch"
    "display-brightness-readback.patch"
)

SUSFS_HOOK_SITES=(
    "kernel/sys.c:ksu_handle_setresuid"
    "fs/exec.c:ksu_handle_execveat"
    "fs/open.c:ksu_handle_faccessat"
    "fs/read_write.c:ksu_handle_sys_read"
    "fs/stat.c:ksu_handle_stat"
    "fs/stat.c:ksu_handle_vfs_fstat"
    "kernel/reboot.c:ksu_handle_sys_reboot"
    "drivers/input/input.c:ksu_handle_input_handle_event"
)

INTEGRATION_NAME="Moonstone Integration"
INTEGRATION_EMAIL="integration@moonstone.invalid"

load_pins() {
    local pins="$1"
    local name
    require_file "$pins"
    . "$pins"
    for name in KERNEL_SHA KERNEL_BASE_SHA KERNEL_REF BAKASU_SHA SUSFS_BACKPORT_SHA WIREGUARD_SHA; do
        [ -n "${!name:-}" ] || die "$name is not set in $pins"
    done
}

assert_merge_commit() {
    local directory="$1"
    local commit="$2"
    local parents
    parents="$(git -C "$directory" rev-list --parents -n1 "$commit" 2>/dev/null | awk '{ print NF }')"
    [ -n "$parents" ] || die "cannot read $commit in $directory"
    [ "$parents" = "3" ] || die "$commit is not a two-parent merge commit"
}

trailer_value() {
    local message="$1"
    local key="$2"
    printf '%s\n' "$message" | sed -n "s/^${key}:[ ]*//p" | tail -n 1
}

assert_field() {
    local message="$1"
    local key="$2"
    local expected="$3"
    local actual
    actual="$(trailer_value "$message" "$key")"
    [ "$actual" = "$expected" ] || die "integration commit trailer $key is ${actual:-<absent>}, expected $expected"
}

assert_patch_hashes() {
    local message="$1"
    local patches="$2"
    local name recorded actual
    for name in "${PATCH_ORDER[@]}"; do
        require_file "$patches/$name"
        recorded="$(printf '%s\n' "$message" | sed -n "s/^Patch-SHA256: ${name} //p" | tail -n 1)"
        actual="$(sha256_file "$patches/$name")"
        [ -n "$recorded" ] || die "integration commit has no Patch-SHA256 trailer for $name"
        [ "$recorded" = "$actual" ] ||
            die "Patch-SHA256 for $name is $recorded, $patches/$name hashes to $actual"
    done
}

assert_susfs_sources() {
    local directory="$1"
    require_file "$directory/fs/susfs.c"
    require_file "$directory/include/linux/susfs.h"
    require_file "$directory/include/linux/susfs_def.h"
    grep -q 'SUSFS_VERSION "v2.4.0"' "$directory/include/linux/susfs.h" ||
        die "susfs.h is not 2.4.0"
    grep -q 'susfs_add_sus_map' "$directory/fs/susfs.c" ||
        die "susfs.c lacks the sus_map command"
    grep -q "obj-\$(CONFIG_KSU_SUSFS) += susfs.o" "$directory/fs/Makefile" ||
        die "fs/Makefile lacks the susfs object rule"
}

assert_ksu_wiring() {
    local directory="$1"
    grep -q "obj-\$(CONFIG_KSU) += kernelsu/" "$directory/drivers/Makefile" ||
        die "drivers/Makefile lacks the kernelsu object"
    grep -q 'source "drivers/kernelsu/Kconfig"' "$directory/drivers/Kconfig" ||
        die "drivers/Kconfig lacks the kernelsu source line"
    [ -f "$directory/drivers/kernelsu/Kbuild" ] ||
        die "drivers/kernelsu is not the BakaSU kernel tree"
    [ ! -L "$directory/drivers/kernelsu" ] ||
        die "drivers/kernelsu is a symlink"
    [ ! -e "$directory/KernelSU" ] ||
        die "the kernel tree carries a KernelSU directory"
}

assert_ksu_hook_sites() {
    local directory="$1"
    local site file symbol
    for site in "${SUSFS_HOOK_SITES[@]}"; do
        file="${site%%:*}"
        symbol="${site##*:}"
        grep -q "$symbol" "$directory/$file" || die "missing hook site $symbol in $file"
    done
}

assert_wireguard_wiring() {
    local directory="$1"
    require_file "$directory/drivers/net/wireguard/Kbuild"
    require_file "$directory/drivers/net/wireguard/Kconfig"
    grep -q "obj-\$(CONFIG_WIREGUARD) += wireguard/" "$directory/drivers/net/Makefile" ||
        die "drivers/net/Makefile lacks the wireguard object"
    grep -q 'source "drivers/net/wireguard/Kconfig"' "$directory/drivers/net/Kconfig" ||
        die "drivers/net/Kconfig lacks the wireguard source line"
}

assert_provenance() {
    local directory="$1"
    local recorded
    require_file "$directory/drivers/kernelsu/PROVENANCE"
    recorded="$(sed -n 's/^sha //p' "$directory/drivers/kernelsu/PROVENANCE")"
    [ "$recorded" = "$BAKASU_SHA" ] ||
        die "drivers/kernelsu/PROVENANCE records ${recorded:-<none>}, pinned $BAKASU_SHA"
}

assert_no_rejects() {
    local directory="$1"
    local rejects
    rejects="$(cd "$directory" && find . -path ./.git -prune -o -name '*.rej' -print)"
    [ -z "$rejects" ] || die "patch rejects in $directory: $rejects"
}

assert_no_patch_artifacts() {
    local directory="$1"
    local artifacts
    artifacts="$(cd "$directory" && find . -path ./.git -prune -o \( -name '*.rej' -o -name '*.orig' \) -print)"
    [ -z "$artifacts" ] || die "patch artifacts in $directory: $artifacts"
}

assert_no_gitlink() {
    local directory="$1"
    local revision="$2"
    local gitlinks
    gitlinks="$(git -C "$directory" ls-tree -r "$revision" | awk '$1 == "160000" { print $4 }')"
    [ -z "$gitlinks" ] || die "$revision records a gitlink: $gitlinks"
}

write_bakasu_provenance() {
    local file="$1"
    local sha="$2"
    {
        printf 'repository %s\n' "${BAKASU_REPO:-unknown}"
        printf 'ref %s\n' "${BAKASU_REF:-unknown}"
        printf 'sha %s\n' "$sha"
    } >"$file"
}

install_bakasu_tree() {
    local kernel_dir="$1"
    local source="$2"
    local sha="$3"
    local destination="$kernel_dir/drivers/kernelsu"
    git -C "$source" cat-file -e "$sha^{commit}" 2>/dev/null || die "bakasu commit $sha is not in $source"
    rm -rf "$destination"
    mkdir -p "$destination"
    git -C "$source" archive --format=tar "$sha" kernel |
        tar -x -C "$destination" --strip-components=1
    write_bakasu_provenance "$destination/PROVENANCE" "$sha"
}

wire_kernelsu_driver() {
    local kernel_dir="$1"
    local makefile="$kernel_dir/drivers/Makefile"
    local kconfig="$kernel_dir/drivers/Kconfig"
    require_file "$makefile"
    require_file "$kconfig"
    if ! grep -q "obj-\$(CONFIG_KSU) += kernelsu/" "$makefile"; then
        printf "\nobj-\$(CONFIG_KSU) += kernelsu/\n" >>"$makefile"
    fi
    if ! grep -q 'source "drivers/kernelsu/Kconfig"' "$kconfig"; then
        awk 'BEGIN { inserted = 0 }
            /^endmenu$/ && !inserted { print "source \"drivers/kernelsu/Kconfig\""; inserted = 1 }
            { print }' "$kconfig" >"$kconfig.kernelsu"
        mv "$kconfig.kernelsu" "$kconfig"
    fi
}

apply_local_patch() {
    local kernel_dir="$1"
    local patch="$2"
    require_file "$patch"
    git -C "$kernel_dir" apply --whitespace=nowarn "$patch" || die "failed to apply $patch"
}

run_backport_series() {
    local kernel_dir="$1"
    local backport_dir="$2"
    require_executable "$backport_dir/scripts/apply.sh"
    "$backport_dir/scripts/apply.sh" "$kernel_dir"
}

install_wireguard_tree() {
    local kernel_dir="$1"
    local source="$2"
    local sha="$3"
    local destination="$kernel_dir/drivers/net/wireguard"
    git -C "$source" cat-file -e "$sha^{commit}" 2>/dev/null || die "wireguard commit $sha is not in $source"
    rm -rf "$destination"
    mkdir -p "$destination"
    git -C "$source" archive --format=tar "$sha" src |
        tar -x -C "$destination" --strip-components=1
}

wire_wireguard_driver() {
    local kernel_dir="$1"
    local makefile="$kernel_dir/drivers/net/Makefile"
    local kconfig="$kernel_dir/drivers/net/Kconfig"
    require_file "$makefile"
    require_file "$kconfig"
    if ! grep -q "obj-\$(CONFIG_WIREGUARD) += wireguard/" "$makefile"; then
        printf "\nobj-\$(CONFIG_WIREGUARD) += wireguard/\n" >>"$makefile"
    fi
    if ! grep -q 'source "drivers/net/wireguard/Kconfig"' "$kconfig"; then
        printf '\nsource "drivers/net/wireguard/Kconfig"\n' >>"$kconfig"
    fi
}

build_commit_message() {
    local patches="$1"
    local name
    printf 'kernel: integrate BakaSU, SUSFS 2.4.0, WireGuard and local patches\n'
    printf '\n'
    printf 'Generated by scripts/integrate.sh --create. Do not edit; regenerate.\n'
    printf '\n'
    printf 'Moonstone-Integration: 1\n'
    printf 'Base: %s\n' "$KERNEL_BASE_SHA"
    printf 'BakaSU: %s\n' "$BAKASU_SHA"
    printf 'SUSFS-Backport: %s\n' "$SUSFS_BACKPORT_SHA"
    printf 'WireGuard: %s\n' "$WIREGUARD_SHA"
    while IFS= read -r name; do
        printf 'Patch-SHA256: %s %s\n' "$name" "$(sha256_file "$patches/$name")"
    done < <(printf '%s\n' "${PATCH_ORDER[@]}" | LC_ALL=C sort)
}

commit_integration() {
    local directory="$1"
    local message="$2"
    local epoch="$3"
    GIT_AUTHOR_NAME="$INTEGRATION_NAME" \
        GIT_AUTHOR_EMAIL="$INTEGRATION_EMAIL" \
        GIT_AUTHOR_DATE="$epoch +0000" \
        GIT_COMMITTER_NAME="$INTEGRATION_NAME" \
        GIT_COMMITTER_EMAIL="$INTEGRATION_EMAIL" \
        GIT_COMMITTER_DATE="$epoch +0000" \
        git -C "$directory" -c commit.gpgsign=false commit -q --no-verify -F "$message"
}

check_integration() {
    local directory="$1"
    local patches="$2"
    local message
    assert_checkout "$directory" "$KERNEL_SHA" "kernel"
    assert_clean_checkout "$directory" "kernel"
    assert_parent "$directory" "$KERNEL_SHA" "$KERNEL_BASE_SHA"
    assert_merge_commit "$directory" "$KERNEL_BASE_SHA"
    message="$(git -C "$directory" log -1 --format=%B "$KERNEL_SHA")"
    assert_field "$message" Moonstone-Integration 1
    assert_field "$message" Base "$KERNEL_BASE_SHA"
    assert_field "$message" BakaSU "$BAKASU_SHA"
    assert_field "$message" SUSFS-Backport "$SUSFS_BACKPORT_SHA"
    assert_field "$message" WireGuard "$WIREGUARD_SHA"
    assert_patch_hashes "$message" "$patches"
    assert_susfs_sources "$directory"
    assert_ksu_wiring "$directory"
    assert_ksu_hook_sites "$directory"
    assert_wireguard_wiring "$directory"
    assert_provenance "$directory"
    assert_no_gitlink "$directory" "$KERNEL_SHA"
    assert_no_patch_artifacts "$directory"
}

create_integration() {
    local kernel_dir="$1"
    local patches="$2"
    local bakasu_dir="$3"
    local backport_dir="$4"
    local wireguard_dir="$5"
    local expect="${6:-}"
    local message_file
    local head
    local sha
    local tree
    local epoch
    local name
    assert_clean_checkout "$kernel_dir" "kernel"
    head="$(git -C "$kernel_dir" rev-parse HEAD)"
    case "$head" in
        "$KERNEL_BASE_SHA" | "$KERNEL_SHA") ;;
        *) die "kernel HEAD $head is neither the base $KERNEL_BASE_SHA nor the pinned integration $KERNEL_SHA" ;;
    esac
    git -C "$kernel_dir" switch -q --detach "$KERNEL_BASE_SHA"
    assert_merge_commit "$kernel_dir" "$KERNEL_BASE_SHA"
    install_bakasu_tree "$kernel_dir" "$bakasu_dir" "$BAKASU_SHA"
    wire_kernelsu_driver "$kernel_dir"
    for name in "${PATCH_ORDER[@]}"; do
        apply_local_patch "$kernel_dir" "$patches/$name"
    done
    run_backport_series "$kernel_dir" "$backport_dir"
    assert_no_rejects "$kernel_dir"
    install_wireguard_tree "$kernel_dir" "$wireguard_dir" "$WIREGUARD_SHA"
    wire_wireguard_driver "$kernel_dir"
    assert_susfs_sources "$kernel_dir"
    assert_ksu_wiring "$kernel_dir"
    assert_ksu_hook_sites "$kernel_dir"
    assert_wireguard_wiring "$kernel_dir"
    assert_provenance "$kernel_dir"
    assert_no_patch_artifacts "$kernel_dir"
    message_file="$(mktemp "${TMPDIR:-/tmp}/moonstone-integration.XXXXXX")"
    build_commit_message "$patches" >"$message_file"
    epoch="$(git -C "$kernel_dir" log -1 --format=%ct "$KERNEL_BASE_SHA")"
    git -C "$kernel_dir" -c core.autocrlf=false add -A
    commit_integration "$kernel_dir" "$message_file" "$epoch"
    rm -f "$message_file"
    sha="$(git -C "$kernel_dir" rev-parse HEAD)"
    if [ -n "$expect" ] && [ "$sha" != "$expect" ]; then
        git -C "$kernel_dir" diff --stat "$expect" HEAD || true
        die "integration commit $sha is not $expect"
    fi
    assert_no_gitlink "$kernel_dir" HEAD
    tree="$(git -C "$kernel_dir" rev-parse 'HEAD^{tree}')"
    printf '%s tree %s\n' "$sha" "$tree"
}
