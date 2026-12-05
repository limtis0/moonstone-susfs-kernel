#!/usr/bin/env bash

clone_branch() {
    local repo="$1"
    local ref="$2"
    local destination="$3"
    git clone -q --depth 1 --branch "$ref" "$repo" "$destination"
}

clone_commit() {
    local repo="$1"
    local sha="$2"
    local destination="$3"
    git init -q "$destination"
    git -C "$destination" remote add origin "$repo"
    git -C "$destination" fetch -q --depth 1 origin "$sha"
    git -C "$destination" checkout -q --detach FETCH_HEAD
}

checkout_matches() {
    local directory="$1"
    local sha="$2"
    local head
    [ -d "$directory/.git" ] || return 1
    head="$(git -C "$directory" rev-parse HEAD 2>/dev/null)" || return 1
    [ "$head" = "$sha" ]
}

assert_checkout() {
    local directory="$1"
    local sha="$2"
    local label="$3"
    local head
    [ -d "$directory/.git" ] || die "$label is not a git checkout: $directory"
    head="$(git -C "$directory" rev-parse HEAD 2>/dev/null)" || die "$label has no readable HEAD: $directory"
    [ "$head" = "$sha" ] || die "$label HEAD $head does not match pinned $sha"
}

checkout_pinned_commit() {
    local destination="$1"
    local ref="$2"
    local sha="$3"
    if git -C "$destination" cat-file -e "$sha^{commit}" 2>/dev/null; then
        git -C "$destination" checkout -q --detach "$sha"
        return
    fi
    if git -C "$destination" fetch -q --depth 1 origin "$sha"; then
        git -C "$destination" checkout -q --detach FETCH_HEAD
        return
    fi
    log_info "fetching full history to locate pinned commit $sha"
    if [ "$(git -C "$destination" rev-parse --is-shallow-repository)" = true ]; then
        git -C "$destination" fetch -q --unshallow origin "$ref"
    else
        git -C "$destination" fetch -q origin "$ref"
    fi
    git -C "$destination" cat-file -e "$sha^{commit}" 2>/dev/null || die "pinned commit $sha not found in $destination"
    git -C "$destination" checkout -q --detach "$sha"
}

fetch_pinned() {
    local label="$1"
    local repo="$2"
    local ref="$3"
    local sha="$4"
    local destination="$5"
    if [ -d "$destination/.git" ]; then
        log_info "reusing $label checkout at $destination"
    elif [ -e "$destination" ]; then
        die "$label destination exists but is not a git checkout: $destination"
    elif [ -n "$ref" ]; then
        log_info "cloning $label $ref"
        mkdir -p "$(dirname "$destination")"
        clone_branch "$repo" "$ref" "$destination"
        checkout_pinned_commit "$destination" "$ref" "$sha"
    else
        log_info "cloning $label at $sha"
        mkdir -p "$(dirname "$destination")"
        clone_commit "$repo" "$sha" "$destination"
    fi
    assert_checkout "$destination" "$sha" "$label"
}
