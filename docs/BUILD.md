# Build

## Host

- Linux x86_64. Ubuntu 22.04 or newer is the tested host.
- 16 GB RAM minimum, 32 GB recommended.
- 100 GB free disk.
- `git`, `curl`, `zip`, `unzip`, `jq`, `ccache`, `bc`, `bison`, `flex`, `libssl-dev`, `libelf-dev`, `device-tree-compiler`, `cpio`, `rsync`, `xz-utils`, `zstd` and `kmod`.

```
sudo apt-get update
sudo apt-get install -y git curl zip unzip jq ccache bc bison flex libssl-dev libelf-dev device-tree-compiler cpio rsync xz-utils zstd kmod
```

## Sources

`pins.env` names the pinned sources. `scripts/fetch.sh` clones the kernel, BakaSU, SUSFS, AnyKernel3 and toolchain into `work/`; `scripts/integrate.sh` fetches the SUSFS backport through `scripts/fetch-susfs-backport.sh` into `work/susfs-backport` when it runs.

| Source | Ref | SHA |
|---|---|---|
| crDroid SM6375 kernel | `14.0` | `42e99ef7fcd885b2e8c2ebbc7e0c700f1294c52d` |
| BakaSU | `main` | `8b98ae9133db451b18069e162fd888742f7d2dd3` |
| SUSFS | `kernel-5.4` | `76affd70abf61d77feb0a132f61365d6848505df` |
| SUSFS 2.4.0 5.4 backport | `master` | `590a3c4b3e19b035f111bac492d22eddd46fbad8` |
| AnyKernel3 | `master` | `41f04bdb4ee30a44e429c2c1131d5e8bb32b15f1` |
| Android clang 6877366 | `11.0` | `730a4d0dc0bad4a69ce02382daecdebc126c0a7c` |

The kernel pin is provisional: it is the current `14.0` head, which reports 5.4.283, not the stock 5.4.259. The ABI gate will fail until the exact stock source commit is pinned. See [PINS.md](PINS.md).

## Stages

```
make
```

is equivalent to:

```
make verify-pins
make fetch
make verify-checkouts
make integrate
make build
make package
```

`make all` runs the same sequence. `make gate` is a separate stage and is not part of that sequence. Each stage can be run alone once its prerequisites exist.

### verify-pins

Validates that every `*_SHA` in `pins.env` is present, not `UNPINNED` and a full lowercase 40-character commit. It does not inspect `work/`.

### fetch

Clones or reuses the pinned sources and asserts each `HEAD`. An existing checkout is reused only when it is already on the pinned commit; otherwise the build stops and the stale directory must be removed before fetching the new pin.

### verify-checkouts

Runs `scripts/verify-pins.sh` after `fetch`. It compares every `work/*` `HEAD` with the pinned SHA and confirms that the toolchain reports clang 11.0.2. A stale checkout is an error.

### integrate

Assembles the kernel-side SUSFS from the pinned `limtis0/susfs-240-qgki54` backport: it resets `work/kernel` to the pinned commit, clones BakaSU at `BAKASU_SHA`, wires `drivers/kernelsu` and its Kconfig/Makefile entries, applies this device's `patches/kernel/usb-peripheral-reconcile.patch`, runs the backport series and checks the result. The wiring is done here rather than by BakaSU `kernel/setup.sh` because that script is not portable to macOS hosts. The stage ends by confirming SUSFS 2.4.0 sources, the `fs/susfs.o` build rule, the KernelSU wiring and the eight hook sites. Any patch reject stops the build.

### build

Uses `moonstone_defconfig`, applies `configs/moonstone_susfs.fragment`, runs `olddefconfig` and builds `Image` with clang, LLD and the integrated assembler.

### gate

Compares the result with `configs/abi-baseline.json`. The stage is not part of `make`; run it after the build. A failure means the package must not be flashed or released.

### package

Produces `dist/moonstone-susfs-<version>-ak3.zip`, `dist/build-info.json` and `dist/sha256sums.txt`.

### boot image

`make package` produces a flashable zip. For a direct fastboot flash of slot `a`:

```
TEMPLATE=work/boot-a-template.img ./scripts/package-boot.sh work/out-mono/Image work/out-mono/boot-b1.img
fastboot flash boot_a work/out-mono/boot-b1.img
```

`scripts/package-boot.sh` keeps the template header and ramdisk and replaces only the kernel. It first proves it can reproduce the template byte for byte, and stops if it cannot. The template is the stock slot `b` boot image from the APatch backup; any boot image with header version 3 and a 4096-byte page size works as long as its ramdisk matches the installed ROM.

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

`CCACHE_DIR` defaults to `work/ccache`. The workflow caches that directory keyed by a hash of `pins.env`, the config fragment and the ABI baseline.

## Patch conflicts

The kernel-side SUSFS series is maintained in `limtis0/susfs-240-qgki54`, not in this repository. It is generated against 5.4.283 on the current branch; a different kernel pin means running its `tests/smoke.sh` against the new tree and rebasing the series there. Any reject inside `make integrate` stops the build.

When the kernel pin moves to 5.4.259, re-test the series. If a hunk no longer applies, rebase it in the backport repository, raise its pin in `pins.env`, and re-run `make integrate`.

`scripts/integrate.sh` wires BakaSU's KernelSU tree into `drivers/kernelsu` itself; BakaSU `kernel/setup.sh` is not used. The separate SUSFS KernelSU patch is not applied because BakaSU already carries SUSFS support.

## Lint and tests

```
make lint
make test
```

`make lint` runs shellcheck over the pipeline and test shell, shfmt over every pipeline script (`scripts/*.sh`, `scripts/lib/*.sh`, `tests/run.sh`), yamllint over the workflows and `jq empty` over the JSON. `make test` runs `tests/run.sh`; it does not fetch or build.

## ABI failures

If `make gate` fails, do not flash the image. Read [ABI.md](ABI.md), compare the built `.config` with the baseline and confirm the pinned kernel commit. The usual cause is a source pin that is not the stock 5.4.259 tree.
