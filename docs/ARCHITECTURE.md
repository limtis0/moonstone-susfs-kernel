# Architecture

## Purpose

The repository turns a pinned crDroid SM6375 kernel tree into a boot image that keeps the stock vendor module ABI while adding BakaSU and SUSFS. It builds nothing device-specific into git: the ramdisk stays on the device and AnyKernel3 patches the active slot at flash time.

## Components

| Component | Location | Role |
|---|---|---|
| Pin file | `pins.env` | Repository, ref and commit SHA for every external source |
| Pipeline libraries | `scripts/lib/` | Logging, file checks, pinned git checkout, Kconfig parsing |
| Pipeline stages | `scripts/*.sh` | Fetch, integrate, build, gate and package |
| Config fragment | `configs/moonstone_susfs.fragment` | KSU and SUSFS options applied after the defconfig |
| ABI baseline | `configs/abi-baseline.json` | Release, vermagic, kernel SHA and required config values |
| Vendor CRC manifest | `configs/vendor-symvers.json` | Symbol CRCs imported by the stock QGKI vendor modules |
| Packaging inputs | `anykernel/anykernel.sh` | AnyKernel3 device check and boot patching |
| Build glue | `Makefile` | Stable stage names and a `JOBS=2` default |
| CI | `.github/workflows/` | Manual build, lint and test |

## Data flow

```
pins.env
   |
   v
verify-pins ──> pins.env format and SHA shape
   |
   v
fetch ───────> work/kernel, work/bakasu, work/susfs,
   |             work/anykernel3, work/toolchain
   v
verify-checkouts ──> checkout HEADs and clang 11.0.2
   |
   v
integrate ──> fetches work/susfs-backport; kernel tree with KernelSU,
   |           fs/susfs.c and the SUSFS patches
   |
   v
build ──────> work/out/arch/arm64/boot/Image and work/out/.config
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

`make verify-pins` checks that every `*_SHA` in `pins.env` is present, not `UNPINNED` and a full lowercase 40-character SHA. It reads only `pins.env` and does not touch `work/`.

### fetch

`scripts/fetch.sh` sources `pins.env` and calls `fetch_pinned` from `scripts/lib/git.sh`. Each new source is cloned at its ref, moved to the pinned commit and asserted. An existing checkout is reused only if it already matches; a cached toolchain is reused but still asserted against `CLANG_SHA`. A checkout whose `HEAD` differs is an error, not a warning.

### verify-checkouts

`make verify-checkouts` runs `scripts/verify-pins.sh`. It compares every `work/*` `HEAD` with the pinned SHA and runs `clang --version` on the pinned toolchain, requiring clang 11.0.2.

### integrate

`scripts/integrate.sh` performs the kernel-side changes:

1. Resets `work/kernel` to the pinned commit and removes untracked files, so the result never depends on an earlier run.
2. Applies `patches/kernel/usb-peripheral-reconcile.patch`, the driver fix for USB peripheral enumeration.
3. Clones BakaSU at `BAKASU_SHA` into `KernelSU/` and wires `drivers/kernelsu`, `drivers/Makefile` and `drivers/Kconfig` itself; BakaSU `kernel/setup.sh` is not used because its `sed`, `grep -P` and `realpath --` calls fail on a macOS host.
4. Runs the pinned `limtis0/susfs-240-qgki54` series through its `scripts/apply.sh`, which applies the SUSFS 2.4.0 kernel patches and copies `fs/susfs.c`, `include/linux/susfs.h` and `include/linux/susfs_def.h`.
5. Stops on any patch reject.
6. Checks that the sources report SUSFS 2.4.0, that `fs/Makefile` builds `susfs.o`, and that all eight KernelSU hook sites exist.

BakaSU has SUSFS support in the manager, but the kernel still needs these patches and `CONFIG_KSU_SUSFS`.

### build

`scripts/build.sh` runs `moonstone_defconfig`, applies the fragment through `scripts/lib/config.sh`, runs `olddefconfig`, then builds with the pinned clang, LLD and the integrated assembler. `JOBS` defaults to 2 because full LTO and CFI are memory-heavy. The output is an uncompressed `Image` plus `.config`.

### gate

`scripts/abi-gate.sh` compares the build with `configs/abi-baseline.json`:

- kernel SHA
- required `CONFIG_*` values
- `make kernelrelease`
- `linux_banner` in `Image`
- `vermagic` embedded in `Image`, cross-checked against a module when one exists
- vendor symbol CRCs from `configs/vendor-symvers.json`

`make all` runs the gate before `package`. The gate fails closed. A failure means the image must not be flashed or released.

### package

`scripts/package-ak3.sh` copies `anykernel/anykernel.sh` and `Image` into the AnyKernel3 checkout, writes `build-info.json` with all pins, creates the zip and writes SHA-256 checksums.

AnyKernel3 runs on the device. It checks `ro.product.device` against `moonstone` and `stone`, dumps the active boot slot, replaces the kernel and writes the slot back. The ramdisk is preserved. This is why the repository holds no `boot.img`.

## Invariants

- The source of truth is a commit SHA, never a branch head.
- The ABI baseline and `pins.env` name the same kernel commit.
- A package is produced only after the gate passes.
- `work/` and `dist/` are disposable and untracked.
- Shell, YAML, Makefile and config files carry no comments.
- The build never runs on the device and the package never runs on the build host.

## CI

`.github/workflows/build.yml` is a manual `workflow_dispatch` kernel build. It produces an artifact and does not create releases; releases stay manual until the ABI baseline is pinned.

`.github/workflows/ci.yml` runs on every push and pull request. `lint` runs shellcheck, shfmt, yamllint and `jq empty`. `test` runs `tests/run.sh`, which covers the config parser and the pin mismatch failure without fetching or building.

## Failure boundaries

| Failure | Effect |
|---|---|
| Pin format failure | `verify-pins` stops before fetch |
| Checkout mismatch | `verify-checkouts` stops after fetch and before integration |
| Patch reject | `integrate` stops; no build starts |
| Missing KSU or SUSFS symbol | `build` or `gate` stops |
| ABI mismatch | `gate` stops; no zip and no release |
| Package check failure | `package` stops; `dist/` has no release artifact |

## Extension points

- Add a source by adding `*_REPO`, `*_REF` and `*_SHA` to `pins.env`, then a `fetch_pinned` call and a `scripts/verify-pins.sh` entry.
- Add a config option to `configs/moonstone_susfs.fragment`; the parser handles `y`, `n`, `m`, numbers, hex and strings.
- Add a packaging input under `anykernel/` and copy it in `scripts/package-ak3.sh`.
- Add a test to `tests/run.sh`; keep it free of network access and builds.
