# Architecture

## Purpose

The repository turns one pinned kernel commit into an AnyKernel3 package for the crDroid 14.0 / Linux 5.4.302 pair, adding BakaSU and SUSFS. It builds nothing device-specific into git: the ramdisk stays on the device and AnyKernel3 patches the active slot at flash time.

## Components

| Component | Location | Role |
|---|---|---|
| Pin file | `pins.env` | Repository, ref and commit SHA for every external source, plus the kernel base and its tag |
| Pipeline libraries | `scripts/lib/` | Logging, file checks, pinned git checkout, Kconfig parsing, integration rules |
| Pipeline stages | `scripts/*.sh` | Fetch, verify, integrate, build, gate and package |
| Config fragment | `configs/moonstone_susfs.fragment` | KSU and SUSFS options applied after the defconfig |
| ABI baseline | `configs/abi-baseline.json` | Release, vermagic, kernel SHA and required config values |
| Vendor CRC manifest | `configs/vendor-symvers.json` | Symbol CRCs imported by the stock QGKI vendor modules |
| Local patches | `patches/kernel/` | Device changes committed inside the integration commit |
| Packaging inputs | `anykernel/anykernel.sh` | AnyKernel3 device check and boot patching |
| Build glue | `Makefile` | Stable stage names and a `JOBS=2` default |
| CI | `.github/workflows/` | Manual build, path-filtered pin check, lint and test |

## Data flow

```
pins.env
   |
   v
verify-pins ──> pin shape, KERNEL_BASE_SHA, KERNEL_REF
   |
   v
fetch ───────> work/kernel at depth 2, work/bakasu, work/susfs,
   |             work/susfs-backport, work/anykernel3, work/toolchain, work/wireguard
   v
verify-checkouts ──> HEAD, clean tree, tag, parent, trailers, patch hashes,
   |                  integration content, clang 11.0.2
   v
verify-integration ──> repeat the integration assertions; writes nothing
   |
   v
repro-integration ──> rebuild KERNEL_SHA in a scratch worktree and compare
   |
   v
build ──────> work/src (git archive), work/out/.moonstone-source, Image, .config
   |
   v
gate ───────> pass or stop; a failed image is not released
   |
   v
package ────> dist/moonstone-susfs-<version>-ak3.zip
              dist/build-info.json
              dist/sha256sums.txt
```

## Stages

### verify-pins

`make verify-pins` checks every `*_SHA` in `pins.env`, `KERNEL_BASE_SHA` and `KERNEL_REF`. It reads only `pins.env` and does not touch `work/`.

### fetch

`scripts/fetch.sh` sources `pins.env` and calls `fetch_pinned` from `scripts/lib/git.sh`. Each new source is cloned at its ref, moved to the pinned commit and asserted. An existing checkout is reused only when it is clean and already matches; a dirty or stale checkout is an error, not a reset. The kernel is cloned at depth 2 so `KERNEL_BASE_SHA` is present, `KERNEL_REF` must resolve to `KERNEL_SHA`, and the base commit is fetched explicitly if the ref does not carry it.

### verify-checkouts

`make verify-checkouts` runs `scripts/verify-pins.sh`, which calls `check_integration` from `scripts/lib/integration.sh` for the kernel and asserts the other checkouts and clang 11.0.2.

### verify-integration

`make verify-integration` runs `scripts/integrate.sh --check` and writes nothing.

### repro-integration

`make repro-integration` runs `scripts/integration-repro.sh`. It adds a detached worktree of `work/kernel` at `KERNEL_BASE_SHA`, runs `scripts/integrate.sh --create --expect "$KERNEL_SHA"` in it, and removes the worktree. The stage compiles nothing and writes nothing outside the worktree.

### integrate

`scripts/integrate.sh` has two modes and no implicit behaviour:

- `--check` runs the same assertions as `scripts/verify-pins.sh` and writes nothing.
- `--create [--expect SHA]` rebuilds the commit on `KERNEL_BASE_SHA`:

1. exports BakaSU `kernel/` with `git archive "$BAKASU_SHA"` to `drivers/kernelsu/` as real files, with a generated `PROVENANCE`; the `KernelSU/` clone and the `drivers/kernelsu` symlink are not used, because `git archive` does not export gitlinks;
2. wires `drivers/Makefile` and `drivers/Kconfig` itself; BakaSU `kernel/setup.sh` is not used because its `sed`, `grep -P` and `realpath --` calls fail on a macOS host;
3. applies `patches/kernel/usb-peripheral-reconcile.patch` and `patches/kernel/charge-limit.patch` with `git apply`, which checks every hunk before writing;
4. runs the pinned `limtis0/susfs-240-qgki54` series through its `scripts/apply.sh`, which applies the SUSFS 2.4.0 patches and copies `fs/susfs.c`, `include/linux/susfs.h` and `include/linux/susfs_def.h`;
5. exports WireGuard `src/` with `git archive "$WIREGUARD_SHA"` to `drivers/net/wireguard/` and wires its Kconfig and Makefile entry;
6. asserts the SUSFS sources report 2.4.0, that `fs/Makefile` builds `susfs.o`, the KernelSU and WireGuard wiring, the eight KernelSU hook sites, the provenance and the absence of `.rej` and `.orig`;
7. commits one commit with a fixed identity, the base commit date and the recipe trailers.

`--create` refuses a dirty tree and a `HEAD` that is neither the base nor the pinned integration. A failed step leaves the tree as it is and stops; the next run reports it.

### build

`scripts/build.sh` exports `git archive "$KERNEL_SHA"` into `work/src` and builds there with `O=work/out`. It refuses a `work/src` that contains a `.git`, because `scripts/setlocalversion` appends `/<short sha>` in a git checkout. `work/out/.moonstone-source` records the commit, its tree and the source path; the directory is wiped when any of them changes.

### gate

`scripts/abi-gate.sh` compares the build with `configs/abi-baseline.json`:

- the build stamp against `KERNEL_SHA` and its tree, and the absence of `.git` in `work/src`
- the pinned kernel SHA
- required `CONFIG_*` values
- `linux_banner` in `Image`
- `make kernelrelease` in `work/src`
- `vermagic` embedded in `Image`, cross-checked against a module when one exists

Release and vermagic are compared exactly. It then reports vendor symbol CRCs from `configs/vendor-symvers.json`; that report does not fail unless `ABI_STRICT=1` is set. `make all` runs the gate before `package`. The gate fails closed.

### package

`scripts/package-ak3.sh` stages AnyKernel3 from `git archive "$AK3_SHA"` into `work/ak3-stage`, adds `anykernel/anykernel.sh`, `Image` and `build-info.json`, writes the zip and the checksums, and refuses a `work/out` whose stamp names another commit. The pinned AnyKernel3 checkout is never written to.

AnyKernel3 runs on the device. It checks `ro.product.device` against `moonstone` and `stone`, dumps the active boot slot, replaces the kernel and writes the slot back. The ramdisk is preserved. This is why the repository holds no `boot.img`.

## Invariants

- The source of truth is a commit SHA, never a branch head.
- The kernel is one integration commit whose single parent is a two-parent merge commit.
- The integration commit is generated, never edited; its message names every input and the SHA-256 of every local patch.
- The build input is an export of that commit, never a checkout.
- The ABI baseline and `pins.env` name the same kernel commit.
- A package is produced by `make all` only after the gate passes.
- `work/` and `dist/` are disposable and untracked.
- Shell, YAML, Makefile and config files carry no explanatory comments.
- The build never runs on the device and the package never runs on the build host.

## CI

`.github/workflows/build.yml` is a manual `workflow_dispatch` kernel build. It runs verify-pins, fetch, verify-checkouts, verify-integration, repro-integration, build, gate and package, then uploads an artifact.

`.github/workflows/pins.yml` runs on changes to `pins.env`, `patches/`, `scripts/` and `configs/`: verify-pins, fetch, verify-checkouts, verify-integration and repro-integration, with `work/kernel` cached under `KERNEL_SHA`.

`.github/workflows/ci.yml` runs on every push and pull request. `lint` runs shellcheck, shfmt, yamllint, `jq empty` and `py_compile`. `test` runs `tests/run.sh`, which covers the config parser, pin and integration helpers, the commit message, the integration lifecycle in temporary repositories, the vendor CRC report, the ABI gate helpers and boot image repacking without fetching or building.

## Failure boundaries

| Failure | Effect |
|---|---|
| Pin format failure | `verify-pins` stops before fetch |
| Checkout mismatch or dirty checkout | `verify-checkouts` stops after fetch |
| Integration commit not regenerable | `repro-integration` stops before the build |
| Patch reject | `integrate-create` stops; no commit and no build |
| Missing KSU or SUSFS symbol | `build` or `gate` stops |
| ABI or build-stamp mismatch | `gate` stops; no zip and no release |
| Package check failure | `package` stops; `dist/` has no release artifact |

## Extension points

- Add a source by adding `*_REPO`, `*_REF` and `*_SHA` to `pins.env`, then a `fetch_pinned` call and a `scripts/verify-pins.sh` entry. `make verify-pins` picks the new `*_SHA` up automatically.
- Add a device patch as `patches/kernel/<name>.patch` and to `PATCH_ORDER` in `scripts/lib/integration.sh`; its SHA-256 enters the commit message automatically.
- Add a config option to `configs/moonstone_susfs.fragment`; the parser handles `y`, `n`, `m`, numbers, hex and strings.
- Add a packaging input under `anykernel/` and copy it in `scripts/package-ak3.sh`.
- Add a test to `tests/run.sh`; keep it free of network access and builds.
