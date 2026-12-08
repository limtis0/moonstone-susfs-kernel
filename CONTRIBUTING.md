# Contributing

## Ground rules

- No explanatory comments in YAML, Makefile, shell or configuration files. Markdown prose may be commented normally.
- Documentation is no-fluff, minimal and information-rich: facts, commands, paths, versions, SHAs and limits only.
- Use four-space indentation in shell and YAML where practical. The Makefile uses tabs for recipes.
- Never add a moving branch as a build authority. Every external source is pinned by a full commit SHA in `pins.env`.
- Do not commit `work/`, `dist/`, build output, zips, images or caches.
- Do not edit a fetched source in `work/` and call it a fix. Change the pin, the patch or the repository input.
- Automation and agents must not push, tag, create releases or force-push. A human reviews and performs the push.

## Before changing anything

Run the checks that do not need a kernel build:

```
make lint
make test
```

`make lint` runs shellcheck, shfmt, yamllint and `jq empty`. Shellcheck and shfmt cover all pipeline and test shell, yamllint covers the workflows, and `jq empty` covers the JSON. `make test` runs `tests/run.sh`. CI runs the same two jobs on every push and pull request.

## Changing a pin

1. Pick a release tag or commit, not a branch head.
2. Update `pins.env` with the repository, ref and full SHA.
3. Update `docs/PINS.md` and, for a source or license change, `THIRD_PARTY.md`.
4. If the kernel pin moves, update `kernel_sha`, `kernel_release` and `vermagic` in `configs/abi-baseline.json` to the values the new build reports.
5. Run `make verify-pins`, `make fetch`, `make verify-checkouts` and the relevant tests.
6. Do not weaken the ABI baseline to make a build pass.
7. Regenerate `configs/vendor-symvers.json` only from the matching stock QGKI modules; see `docs/ABI.md`.

## Changing the kernel integration

The integration lives in `scripts/integrate.sh` and `patches/kernel/`. The SUSFS kernel series itself lives in `limtis0/susfs-240-qgki54` and is consumed by pinned SHA. Any patch reject stops the build by design. When a reject is legitimate:

1. Fix it in the backport repository, not here.
2. Raise `SUSFS_BACKPORT_SHA` in `pins.env` in the same change.
3. If the reject is device-specific, add a patch under `patches/kernel/` and a check that the resulting call sites exist.
4. Rebuild and run `make gate`.

## Changing configuration

Add options to `configs/moonstone_susfs.fragment`. The parser accepts `y`, `n`, `m`, decimal, hex and string values. A new baseline option belongs in `configs/abi-baseline.json` only when it is part of the ABI this kernel must keep, not because a build happens to set it.

## Tests

`tests/run.sh` must stay fast and offline. It must not run `fetch`, `integrate`, `build` or `package`. Add a test when you change:

- `scripts/lib/config.sh`
- `scripts/lib/common.sh`
- `scripts/lib/git.sh`
- `scripts/abi-gate.sh`
- `scripts/abi-symvers.sh`
- pin verification behavior

Use the existing assertion helpers and keep the output in TAP-like `ok` / `not ok` lines.

## Documentation

- `README.md` is the entry point: project description and build guide.
- `docs/BUILD.md`, `INSTALL.md`, `ROLLBACK.md`, `ABI.md` and `FAQ.md` are user-facing.
- `docs/ARCHITECTURE.md` explains the pipeline and invariants.
- `docs/PINS.md` explains pin state and the kernel blocker.
- `docs/ADR/` records decisions that should not be re-litigated in every PR.

Keep the install instructions honest: the package is flashed from a recovery or a kernel manager, never from the KernelSU module installer.

## Pull request checklist

- [ ] `make lint` passes.
- [ ] `make test` passes.
- [ ] No comments were added to YAML, Makefile, shell or config files.
- [ ] Every source change is pinned by SHA and documented.
- [ ] The ABI baseline was not relaxed to hide a mismatch.
- [ ] No `work/`, `dist/`, boot image, keybox or personal data is included.
- [ ] Install and rollback text still matches the actual package.

## Commits

Keep commits focused. A pin bump, a patch change and a documentation update for the same source belong together. Describe the ABI or behavior effect, not only the file changed.
