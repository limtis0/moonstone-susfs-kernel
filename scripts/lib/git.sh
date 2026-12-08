#!/usr/bin/env bash

is_git_checkout() {
    local directory="$1"
    [ -d "$directory/.git" ] || [ -f "$directory/.git" ]
}

clone_branch() {
    local repo="$1"
    local ref="$2"
    local destination="$3"
    local depth="${4:-1}"
    git clone -q --depth "$depth" --branch "$ref" "$repo" "$destination"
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

assert_checkout() {
    local directory="$1"
    local sha="$2"
    local label="$3"
    local head
    is_git_checkout "$directory" || die "$label is not a git checkout: $directory"
    head="$(git -C "$directory" rev-parse HEAD 2>/dev/null)" || die "$label has no readable HEAD: $directory"
    [ "$head" = "$sha" ] || die "$label HEAD $head does not match pinned $sha"
}

assert_clean_checkout() {
    local directory="$1"
    local label="$2"
    local dirty
    is_git_checkout "$directory" || die "$label is not a git checkout: $directory"
    dirty="$(git -C "$directory" status --porcelain --untracked-files=all 2>/dev/null)" ||
        die "$label status is unreadable: $directory"
    [ -z "$dirty" ] || die "$label checkout is not clean: $dirty"
}

assert_parent() {
    local directory="$1"
    local commit="$2"
    local parent="$3"
    local actual
    actual="$(git -C "$directory" rev-parse --verify --quiet "$commit^" 2>/dev/null)" ||
        die "$commit has no parent, expected $parent"
    [ "$actual" = "$parent" ] || die "$commit parent is $actual, expected $parent"
}

assert_ref_target() {
    local directory="$1"
    local ref="$2"
    local sha="$3"
    local candidate
    local target
    local resolved=0
    for candidate in "refs/tags/$ref" "refs/remotes/origin/$ref" "$ref"; do
        target="$(git -C "$directory" rev-parse --verify --quiet "$candidate^{commit}" 2>/dev/null)" || continue
        resolved=$((resolved + 1))
        [ "$target" = "$sha" ] || die "$candidate is $target, pinned $sha"
    done
    [ "$resolved" -gt 0 ] || die "$ref does not resolve in $directory"
}

ensure_commit() {
    local directory="$1"
    local sha="$2"
    git -C "$directory" cat-file -e "$sha^{commit}" 2>/dev/null && return 0
    git -C "$directory" fetch -q --depth 1 origin "$sha" 2>/dev/null || true
    git -C "$directory" cat-file -e "$sha^{commit}" 2>/dev/null && return 0
    git -C "$directory" fetch -q --deepen 1 origin || die "cannot deepen $directory to reach $sha"
    git -C "$directory" cat-file -e "$sha^{commit}" 2>/dev/null || die "commit $sha is not in $directory"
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
    local depth="${6:-1}"
    if is_git_checkout "$destination"; then
        log_info "reusing $label checkout at $destination"
        git -C "$destination" remote set-url origin "$repo"
        assert_clean_checkout "$destination" "$label"
        checkout_pinned_commit "$destination" "$ref" "$sha"
    elif [ -e "$destination" ]; then
        die "$label destination exists but is not a git checkout: $destination"
    elif [ -n "$ref" ]; then
        log_info "cloning $label $ref at depth $depth"
        mkdir -p "$(dirname "$destination")"
        clone_branch "$repo" "$ref" "$destination" "$depth"
        checkout_pinned_commit "$destination" "$ref" "$sha"
    else
        log_info "cloning $label at $sha"
        mkdir -p "$(dirname "$destination")"
        clone_commit "$repo" "$sha" "$destination"
    fi
    assert_checkout "$destination" "$sha" "$label"
}
