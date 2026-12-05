# moonstone-susfs-kernel

KernelSU (BakaSU) with SUSFS for the POCO X5 5G / Redmi Note 12 5G, codename `moonstone` / `stone`, Qualcomm SM6375, Linux 5.4 QGKI.

## Status

Experimental. The kernel is built from the crDroid 14.0 source tree with BakaSU and the SUSFS `kernel-5.4` patchset. Every build is gated against the stock ABI before it is published.

## Source status

The crDroid 14.0 branch currently reports Linux 5.4.283, while the stock kernel is 5.4.259-qgki-g3ad529ef5970. The ABI gate intentionally fails until `KERNEL_REF` is pinned to the commit that produced the stock kernel.

`patches/susfs-5.4.283-port.patch` keeps the SUSFS integration working on the current branch. It does not make the module ABI match the stock kernel; the exact 5.4.259 source is still required.

## Device baseline

| Item | Value |
|---|---|
| Device | POCO X5 5G / Redmi Note 12 5G |
| Codename | `moonstone` / `stone` |
| SoC | Qualcomm SM6375 |
| ROM | crDroid 10.11, Android 14 |
| Kernel | 5.4.259-qgki-g3ad529ef5970 |
| Defconfig | `moonstone_defconfig` |
| Toolchain | clang 11.0.2, build 6877366, based on r383902b1 |

The stock kernel is built with `CONFIG_LTO_CLANG=y`, `CONFIG_CFI_CLANG=y` and `CONFIG_MODVERSIONS=y`. Those settings are part of the vendor module ABI and are checked by `scripts/abi-gate.sh`.

## Repository layout

```
configs/        ABI baseline and the KSU/SUSFS config fragment
scripts/        fetch, integrate, build, gate, package
docs/           build, install, rollback and ABI notes
anykernel/      AnyKernel3 packaging inputs
.github/        workflow
```

## Build

Requirements: Ubuntu 22.04 or newer, at least 16 GB of RAM, 100 GB of free disk, and `git`, `curl`, `zip`, `unzip`, `jq`, `ccache`, `bc`, `bison`, `flex`, `libssl-dev`, `libelf-dev`, `device-tree-compiler`, `cpio`, `rsync`, `xz-utils`, `zstd` and `kmod`.

```
make fetch
make integrate
make build
make gate
make package
```

`make` runs all five stages. The result is `dist/moonstone-susfs-<version>-ak3.zip`.

The build reads these environment variables:

| Variable | Default |
|---|---|
| `KERNEL_REPO` | crDroid `android_kernel_xiaomi_sm6375` |
| `KERNEL_REF` | `14.0` |
| `BAKASU_REPO` | `Baka-SU/BakaSU` |
| `BAKASU_REF` | `v4.2.0-rc3` |
| `SUSFS_REPO` | `simonpunk/susfs4ksu` |
| `SUSFS_REF` | `kernel-5.4` |
| `JOBS` | `nproc` |

`KERNEL_REF` must be replaced with the exact commit that produced `5.4.259-qgki-g3ad529ef5970` once that commit is identified. A branch name works for a first build, but it is not reproducible.

## Installation

Flash `dist/moonstone-susfs-<version>-ak3.zip` from the KernelSU manager, a recovery, or a kernel manager.

The AnyKernel3 package checks for `moonstone` or `stone`, patches the active `boot` slot, and keeps the existing ramdisk.

## Rollback

The safe rollback is to switch slots. If the current slot is `a`:

```
fastboot --set-active=b
fastboot reboot
```

The other slot must contain a bootable image. Keep a known-good `boot_a` or `boot_b` image available.

## ABI gate

The build refuses to publish when any of these differ from `configs/abi-baseline.json`:

- kernel release string
- `linux_banner`
- `CONFIG_LTO_CLANG`
- `CONFIG_CFI_CLANG`
- `CONFIG_MODVERSIONS`
- `CONFIG_KALLSYMS_ALL`
- `CONFIG_LOCALVERSION`

The gate exists because a kernel that boots but loses Wi-Fi, audio, camera or touch is worse than a kernel that fails the build.

## What this does not fix

SUSFS hides mounts and paths at kernel level. It does not change the ROM identity, the crDroid `ro.crdroid.*` properties, the stock `su` and `adbroot` SELinux policy, or the Play Integrity keybox. DEVICE integrity still depends on an approved keybox.

## Credits

- crDroid Android for the SM6375 kernel source
- BakaSU for the KernelSU fork
- simonpunk for SUSFS
- osm0sis for AnyKernel3
- AOSP for the clang prebuilt

## License

GPL-2.0. See `LICENSE`.
