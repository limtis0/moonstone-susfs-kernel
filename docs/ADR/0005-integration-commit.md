# 0005: One integration commit, built from an export

- Status: Accepted
- Date: 2026-12-08

## Context

The kernel tree was a checkout of the crDroid branch with BakaSU, the SUSFS series, WireGuard and two local patches applied in place by `scripts/integrate.sh` before every build. Three properties were lost:

- `scripts/setlocalversion` appends `/<short sha>` when the source tree is the toplevel of a git repository, so an in-place build reported `5.4.283~positron/<sha>` while the ABI baseline recorded `5.4.283~positron`.
- Nothing recorded which combination of inputs produced an image. A dirty checkout passed `verify-pins`, which compared only `HEAD`.
- A patch edit silently changed the release, and a failed series left a half-integrated tree.

## Decision

1. The kernel source is one commit whose single parent is a two-parent merge commit (crDroid 14.0 merged with the upstream stable release). BakaSU `kernel/` and WireGuard `src/` are vendored into it as real files with `git archive`, the local patches are applied with `git apply`, and the SUSFS series runs through the backport's `apply.sh`.
2. `KERNEL_SHA` is that integration commit, `KERNEL_BASE_SHA` is the merge commit and `KERNEL_REF` is an annotated tag on the integration commit. `HEAD^` must equal `KERNEL_BASE_SHA`.
3. The commit is generated, never edited. Its message carries `Moonstone-Integration: 1`, `Base:`, one trailer per component commit and `Patch-SHA256:` per local patch. A regenerated commit uses a fixed identity and the base commit date, so the same inputs produce the same SHA.
4. The build compiles `git archive "$KERNEL_SHA"` extracted into `work/src` with `O=work/out`. A source tree that contains a `.git` is refused.
5. `make integrate` verifies and writes nothing; `make integrate-create` regenerates; `make verify-integration` regenerates in a throwaway worktree and compares the SHA.

## Consequences

- The release string no longer carries a git suffix, so the gate compares it exactly.
- `make all` proves the pinned commit is regenerable from its inputs in seconds, before the multi-hour build.
- A dirty or divergent checkout cannot pass verification: `HEAD`, the clean tree, the parent, the trailers and the patch hashes are all checked.
- Inputs that are not commits, such as a local patch, are identified by SHA-256 in the commit message.
- Regeneration requires the full integration inputs locally; a partial clone without `KERNEL_BASE_SHA` cannot verify.
- A tag is immutable; a changed input means a new tag and a new `KERNEL_SHA`, not a rewritten commit.
- The BakaSU kernel tree is GPL-2.0 in a GPL-2.0 kernel here; its distribution obligations are listed in `THIRD_PARTY.md`.
