# Pins

Every external source is identified by repository, ref and a full 40-character commit SHA. `pins.env` at the repository root is the only source of truth. Workflows and scripts read it; no branch name is accepted as an authority for what gets built.

## Pin format

`pins.env` is a shell file of plain assignments:

```
KERNEL_REPO=https://github.com/crdroidandroid/android_kernel_xiaomi_sm6375.git
KERNEL_REF=14.0
KERNEL_SHA=42e99ef7fcd885b2e8c2ebbc7e0c700f1294c52d
```

Each source has a `*_REPO`, `*_REF` and `*_SHA`. The `*_REF` is a hint used to find the commit; the `*_SHA` is what is checked out and verified. A checkout whose `HEAD` differs from the pinned SHA is a failure.

`configs/abi-baseline.json` also records the kernel SHA. The ABI gate requires the baseline and `pins.env` to name the same commit.

## Current pins

| Source | Repository | Ref | SHA | State |
|---|---|---|---|---|
| crDroid SM6375 kernel | `crdroidandroid/android_kernel_xiaomi_sm6375` | `14.0` | `42e99ef7fcd885b2e8c2ebbc7e0c700f1294c52d` | Provisional, reports 5.4.283 |
| BakaSU | `Baka-SU/BakaSU` | `main` | `8b98ae9133db451b18069e162fd888742f7d2dd3` | Pinned |
| SUSFS | `simonpunk/susfs4ksu` | `kernel-5.4` | `76affd70abf61d77feb0a132f61365d6848505df` | Pinned |
| SUSFS 2.4.0 5.4 backport | `limtis0/susfs-240-qgki54` | `master` | `590a3c4b3e19b035f111bac492d22eddd46fbad8` | Pinned |
| AnyKernel3 | `osm0sis/AnyKernel3` | `master` | `41f04bdb4ee30a44e429c2c1131d5e8bb32b15f1` | Pinned |
| Android clang 6877366 | `prorooter007/android_prebuilts_clang_host_linux-x86_clang-6877366` | `11.0` | `730a4d0dc0bad4a69ce02382daecdebc126c0a7c` | Pinned, clang 11.0.2 |

## Verification

`make verify-pins` validates that every `*_SHA` is present, is not `UNPINNED` and is a full lowercase 40-character SHA. It reads only `pins.env`.

After `make fetch`, `make verify-checkouts` runs `scripts/verify-pins.sh`. It checks every checkout under `work/` against its pinned SHA and confirms that the toolchain reports clang 11.0.2. `fetch_pinned` also asserts each checkout after cloning or reusing it.

A SHA mismatch stops the pipeline with the source name, its `HEAD` and the expected commit.

## The kernel pin blocker

The stock device reports:

```
5.4.259-qgki-g3ad529ef5970
```

The current crDroid `14.0` head reports 5.4.283. It does not produce the stock release string, and the ABI gate fails by design. `configs/abi-baseline.json` also has `kernel_sha` set to `UNPINNED`. The exact commit that produced the stock kernel has to be found before a release can pass.

The `g3ad529ef5970` suffix is a vendor revision, not necessarily the crDroid commit SHA. Use one of these to identify the source:

- the vendor kernel source drop for the installed crDroid build
- the crDroid or Xiaomi kernel history around the 5.4.259 release
- a boot image from the same ROM, checked with `uname -r` and `strings` on `Image`

Once the commit is known:

1. Set `KERNEL_SHA` in `pins.env` and `kernel_sha` in `configs/abi-baseline.json` to the same 40-character SHA.
2. Keep `kernel_release` and `vermagic` at the stock values.
3. Remove the stale `work/kernel` checkout so `fetch` clones the pinned commit. `make clean` removes `work/` and `dist/`.
4. Run `make verify-pins`, `make fetch`, `make verify-checkouts`, `make integrate`, `make build` and `make gate`.
5. Re-run `make integrate`; the SUSFS series lives in `limtis0/susfs-240-qgki54` and is tested against the new tree by that repository's `tests/smoke.sh`. Raise `SUSFS_BACKPORT_SHA` if the series changes.
6. Only then cut a `v*` tag.

Do not weaken the baseline to make the gate pass. A green gate against the wrong ABI is worse than a red gate.

## Updating any other pin

1. Choose a release tag or commit, not a moving branch head.
2. Replace the `*_REF` and `*_SHA` pair in `pins.env`.
3. Run `make fetch`. Existing checkouts are reused only when they already match the pin; a stale checkout stops the fetch and must be removed before retrying.
4. Run `make verify-pins`, `make verify-checkouts` and the relevant tests.
5. Update `docs/PINS.md` and `THIRD_PARTY.md` when the license or source changes.

If a source is replaced rather than advanced, update its repository URL, ref, SHA and the matching table entry in one change.
