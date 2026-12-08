# Build

## Host

- Linux x86_64, Ubuntu 22.04 or newer.
- 16 GB RAM minimum, 32 GB recommended.
- 100 GB free disk.
- `git`, `curl`, `zip`, `unzip`, `jq`, `ccache`, `bc`, `bison`, `flex`, `libssl-dev`, `libelf-dev`, `device-tree-compiler`, `cpio`, `rsync`, `xz-utils`, `zstd`, `kmod`, `patch` and `python3`.

```
sudo apt-get update
sudo apt-get install -y git curl zip unzip jq ccache bc bison flex libssl-dev libelf-dev device-tree-compiler cpio rsync xz-utils zstd kmod patch python3
```

## Sources

`pins.env` names the pinned sources. `scripts/fetch.sh` clones the kernel, BakaSU, SUSFS, the SUSFS 2.4.0 backport, AnyKernel3, the toolchain and WireGuard into `work/`.

| Source | Ref | SHA | Depth |
|---|---|---|---|
| Integration kernel | `v5.4.302-merge` | `5ca054ef75ec1f5edcf40bd69c816a38c827a6c7` | 2 |
| BakaSU | `main` | `8b98ae9133db451b18069e162fd888742f7d2dd3` | 1 |
| SUSFS | `kernel-5.4` | `76affd70abf61d77feb0a132f61365d6848505df` | 1 |
| SUSFS 2.4.0 5.4 backport | `master` | `588f5674b897b62516ef1bb197cd3408daae9f84` | 1 |
| AnyKernel3 | `master` | `41f04bdb4ee30a44e429c2c1131d5e8bb32b15f1` | 1 |
| Android clang 6877366 | `11.0` | `730a4d0dc0bad4a69ce02382daecdebc126c0a7c` | 1 |
| WireGuard | `v1.0.20220627` | `18fbcd68a35a892527345dc5679d0b2d860ee004` | 1 |

The kernel is cloned at depth 2 so its parent (`KERNEL_BASE_SHA`) is present and the integration commit can be verified. The kernel pin is the integration commit; `KERNEL_BASE_SHA` is the merge commit it was created on. See [PINS.md](PINS.md) and [ABI.md](ABI.md).

## Stages

```
make
```

is equivalent to:

```
make verify-pins
make fetch
make verify-checkouts
make verify-integration
make build
make gate
make package
```

Each stage can be run alone once its prerequisites exist.

### verify-pins

Validates that every `*_SHA` in `pins.env` is present, not `UNPINNED` and a full lowercase 40-character commit, that `KERNEL_BASE_SHA` has the same shape, and that `KERNEL_REF` is set. It does not inspect `work/`.

### fetch

Clones or reuses the pinned sources and asserts each `HEAD`. A reused checkout must be clean, and the kernel fetch requires `KERNEL_REF` to resolve to `KERNEL_SHA` and `KERNEL_BASE_SHA` to be present. A stale or dirty checkout stops the fetch; nothing is reset.

### verify-checkouts

Runs `scripts/verify-pins.sh` after `fetch`. For the kernel it checks the `HEAD`, the clean tree, the tag, the parent, every message trailer, the patch hashes and the integration content; for the other sources it checks `HEAD`, the clean tree and clang 11.0.2. See [PINS.md](PINS.md).

### verify-integration

Runs `scripts/integrate.sh --check` after `verify-checkouts`: it repeats the integration assertions on the pinned commit and writes nothing.

### repro-integration

Runs `scripts/integration-repro.sh`: it creates a throwaway worktree at `KERNEL_BASE_SHA`, runs `scripts/integrate.sh --create --expect "$KERNEL_SHA"` there and removes it. A match proves the pinned commit is regenerable from its declared inputs. No compile is involved. CI runs it before the build.

### integrate

`make integrate` runs `scripts/integrate.sh --check`. It changes nothing. `make integrate-create` runs `scripts/integrate.sh --create`, which rebuilds the integration commit from the pinned components.

`--create` refuses a dirty tree, requires `HEAD` to be the base or the pinned integration, switches to `KERNEL_BASE_SHA`, and then:

1. exports BakaSU `kernel/` with `git archive` into `drivers/kernelsu/` as real files, with `drivers/kernelsu/PROVENANCE` recording repository, ref and SHA;
2. appends the KernelSU object to `drivers/Makefile` and inserts its Kconfig source before the last `endmenu` of `drivers/Kconfig`;
3. applies `patches/kernel/usb-peripheral-reconcile.patch` and `patches/kernel/charge-limit.patch` with `git apply`;
4. runs the SUSFS 2.4.0 series through `work/susfs-backport/scripts/apply.sh`;
5. exports WireGuard `src/` with `git archive` into `drivers/net/wireguard/` and wires `drivers/net/Kconfig` and `drivers/net/Makefile`;
6. checks the SUSFS sources, the KernelSU and WireGuard wiring, the eight hook sites and the absence of `.rej` and `.orig` files;
7. commits everything as one commit with the identity `Moonstone Integration <integration@moonstone.invalid>`, the base commit date, and the `Base:`/component/`Patch-SHA256` trailers.

The result is deterministic: the same inputs produce the same commit SHA. `--expect <sha>` fails when the result differs and prints the content difference.

### build

```
scripts/build.sh
```

exports `git archive "$KERNEL_SHA"` from `work/kernel` into `work/src`, writes `work/out/.moonstone-source` (`sha`, `tree`, `srctree`), then runs `moonstone_defconfig`, applies `configs/moonstone_susfs.fragment`, runs `olddefconfig` and builds `Image` with clang, LLD and the integrated assembler from `work/src` with `O=work/out`.

The source is never a git checkout. `scripts/setlocalversion` appends `/<short sha>` when the source tree is the toplevel of a git repository, so an in-place build reports `5.4.302~positron/<sha>`; the export reports `5.4.302~positron`. The build refuses a `work/src` that has a `.git`.

`work/out` survives between builds only while its stamp names the same commit, tree and source path. A different stamp wipes it, because `O=` records the absolute source path.

### gate

Compares the result with `configs/abi-baseline.json`: the build stamp against `KERNEL_SHA` and its tree, the pinned kernel SHA, every required `CONFIG_*` value, `linux_banner` in `Image`, `make kernelrelease` and the image vermagic. Release strings are compared exactly; a `/<sha>` suffix fails. It then reports vendor symbol CRCs; that report does not fail unless `ABI_STRICT=1` is set. `make all` runs this stage before `package`. A failure means the package must not be flashed or released.

### package

Produces `dist/moonstone-susfs-<version>-ak3.zip`, `dist/build-info.json` and `dist/sha256sums.txt`. AnyKernel3 is staged from `git archive "$AK3_SHA"` into `work/ak3-stage`, so the pinned checkout stays clean. `build-info.json` records `kernel_sha`, `kernel_base_sha` and every component SHA. The stage refuses a `work/out` whose stamp names another commit.

### boot image

`make package` produces a flashable zip. For a direct fastboot flash of slot `a`:

```
TEMPLATE=work/boot-a-template.img ./scripts/package-boot.sh work/out/arch/arm64/boot/Image
fastboot flash boot_a work/out/boot.img
```

`scripts/package-boot.sh` keeps the template header and ramdisk and replaces only the kernel. It first proves it can reproduce the template byte for byte, and stops if it cannot. The template is a stock boot image from an APatch backup; any boot image with header version 3 and a 4096-byte page size works as long as its ramdisk matches the installed ROM.

## Memory and jobs

The kernel uses full LTO and CFI. Linking is the memory peak, and `JOBS=4` on a 16 GB host commonly ends in an OOM kill. The Makefile defaults to `JOBS=2`, and the CI workflow sets the same. Lower it to 1 on a small host; do not raise it without enough RAM.

```
make JOBS=1
```

## ccache

The CI workflow runs the compiler through ccache:

```
CC="ccache clang" HOSTCC="ccache gcc" make build
```

`CCACHE_DIR` defaults to `work/ccache`. The workflow caches that directory keyed by a hash of `pins.env`, the config fragment, the ABI baseline and `patches/kernel/*.patch`.

## Patch conflicts

The kernel-side SUSFS series is maintained in `limtis0/susfs-240-qgki54`, not in this repository. It is generated against 5.4.302 on the current base; a different kernel base means running its `tests/smoke.sh` against the new tree and rebasing the series there. Any reject inside `make integrate-create` stops before a commit is written.

If a hunk no longer applies, rebase it in the backport repository, raise `SUSFS_BACKPORT_SHA` in `pins.env`, and regenerate the integration commit. A device-specific change belongs in `patches/kernel/`.

`scripts/integrate.sh --create` wires BakaSU's KernelSU tree into `drivers/kernelsu` itself; BakaSU `kernel/setup.sh` is not used. The separate SUSFS KernelSU patch is not applied because BakaSU already carries SUSFS support.

## Lint and tests

```
make lint
make test
```

`make lint` runs shellcheck over the pipeline, test and AnyKernel3 shell, shfmt over every pipeline script and `anykernel/anykernel.sh`, yamllint over the workflows, `jq empty` over the JSON and `py_compile` over `scripts/tools`. `make test` runs `tests/run.sh`; it does not fetch or build. Lint and tests also need `shellcheck`, `shfmt` and `yamllint` on the host.

## ABI failures

If `make gate` fails, do not flash the image. Read [ABI.md](ABI.md), compare the built `.config` with the baseline, confirm the pinned kernel commit and confirm that `work/out/.moonstone-source` names it. The usual causes are a source pin that does not match the baseline, a build from a git checkout, and a stale `work/out`.
