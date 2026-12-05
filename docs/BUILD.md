# Build

## Host

Ubuntu 22.04 or newer, 16 GB RAM, 100 GB free disk.

```
sudo apt-get update
sudo apt-get install -y git curl zip unzip jq ccache bc bison flex libssl-dev libelf-dev device-tree-compiler cpio rsync xz-utils zstd kmod
```

## Sources

`scripts/fetch.sh` clones these pinned sources into `work/`:

| Source | Default ref |
|---|---|
| crDroid SM6375 kernel | `14.0` |
| BakaSU | `v4.2.0-rc3` |
| SUSFS | `kernel-5.4` |
| AnyKernel3 | `master` |
| clang 6877366 | `11.0` |

`KERNEL_REF` should be replaced with the exact commit that produced `5.4.259-qgki-g3ad529ef5970`. A branch name is accepted for the first build but is not reproducible.

## Stages

```
make fetch
make integrate
make build
make gate
make package
```

`make integrate` runs BakaSU `setup.sh`, applies the SUSFS KernelSU patch, copies the SUSFS kernel sources, and applies `50_add_susfs_in_kernel-5.4.patch`.

`make build` uses `moonstone_defconfig`, applies `configs/moonstone_susfs.fragment`, runs `olddefconfig`, and builds `Image` with clang, LLD and the integrated assembler.

`make gate` compares the result against `configs/abi-baseline.json`.

`make package` produces `dist/moonstone-susfs-<version>-ak3.zip`.

## Patch conflicts

The SUSFS KernelSU patch targets upstream KernelSU. BakaSU is a KernelSU fork, so `10_enable_susfs_for_ksu.patch` can conflict after a BakaSU rebase. When that happens, rebase the patch against the pinned BakaSU tag and keep the result in the repository before changing `BAKASU_REF`.

The kernel-side `50_add_susfs_in_kernel-5.4.patch` is less likely to conflict because it touches the kernel tree, not the root manager.

## Build cache

`ccache` is used when `CC` and `HOSTCC` point at it:

```
CC="ccache clang" HOSTCC="ccache gcc" make build
```

## ABI failures

If `make gate` fails, do not flash the image. Read `docs/ABI.md` and compare the built `.config` with the stock configuration.
