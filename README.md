# moonstone-susfs-kernel

A reproducible BakaSU with SUSFS kernel build for the POCO X5 5G and Redmi Note 12 5G (`moonstone` / `stone`), Qualcomm SM6375, Linux 5.4 QGKI, crDroid 10.11 Android 14.

## Status

| Check | State | Detail |
|---|---|---|
| Build | Passing | The kernel builds with BakaSU main and SUSFS 2.4.0 under full LTO and CFI. The ABI gate still reports the known 5.4.283 differences. |
| Device boot | Validated | Slot `a` boots on hardware with BakaSU main, SUSFS 2.4.0 and SELinux hide. |
| Device checks | Passing | `tests/device-check.sh` reports 8 passed, 0 failed against the running device. |
| ABI | Blocked | The branch reports 5.4.283; the stock kernel is 5.4.259-qgki-g3ad529ef5970. |
| Release | None | 0.2.0 is unreleased. Tags publish only after the gate passes. |

The pipeline, pin verification, ABI gate and packaging are in place. The missing piece is the exact source commit that produced the stock kernel.

## Current blockers

1. `pins.env` records the head of crDroid `14.0`, which reports Linux 5.4.283, and `configs/abi-baseline.json` still has `kernel_sha` set to `UNPINNED`. The stock device runs 5.4.259-qgki-g3ad529ef5970, so the release string and module ABI do not match.
2. SUSFS comes from the separate `limtis0/susfs-240-qgki54` backport, pinned by SHA in `pins.env`. It carries SUSFS 2.4.0 for 5.4, the KernelSU hook sites and this device's USB cold-boot hack. It does not make the ABI match 5.4.259; it has to be re-checked once the kernel pin moves.
3. No release artifact exists. The release job is wired but has never run with a green gate.

Do not flash a build that fails `make gate` unless you accept the ABI risk described in [docs/ABI.md](docs/ABI.md).

## Install

The zip is an AnyKernel3 package. Flash it from a recovery or a kernel manager. Do not install it with the KernelSU module installer.

1. Keep a known-good boot image for the current slot and confirm the other slot boots.
2. Confirm the bootloader is unlocked and `adb` and `fastboot` work.
3. Flash `dist/moonstone-susfs-<version>-ak3.zip` from the recovery (`adb sideload`) or from a kernel manager that accepts AnyKernel3 zips.
4. Reboot and verify `uname -r`, root, Wi-Fi, audio, camera, touch, calls and mobile data.

AnyKernel3 checks for `moonstone` or `stone`, patches the active `boot` slot and keeps the existing ramdisk. It is not a KernelSU module: the KernelSU manager's Modules screen installs modules into the mounted system, not a boot image.

See [docs/INSTALL.md](docs/INSTALL.md) for the full procedure and [docs/ROLLBACK.md](docs/ROLLBACK.md) for recovery.

## Build requirements

- Linux x86_64. Ubuntu 22.04 or newer is the tested host.
- 16 GB RAM minimum, 32 GB recommended.
- 100 GB free disk.
- `git`, `curl`, `zip`, `unzip`, `jq`, `ccache`, `bc`, `bison`, `flex`, `libssl-dev`, `libelf-dev`, `device-tree-compiler`, `cpio`, `rsync`, `xz-utils`, `zstd` and `kmod`.

The build uses full LTO and CFI, which are memory-heavy. `make` defaults to `JOBS=2`; the CI workflow sets the same. Raising `JOBS` on a 16 GB host usually ends in an OOM kill or a very slow swap-bound build.

```
make
```

`make` runs `verify-pins`, `fetch`, `verify-checkouts`, `integrate`, `build`, `gate` and `package`. The result is `dist/moonstone-susfs-<version>-ak3.zip`, `dist/build-info.json` and `dist/sha256sums.txt`.

Individual stages:

```
make verify-pins
make fetch
make verify-checkouts
make integrate
make build
make gate
make package
```

`make lint` and `make test` do not fetch or build.

See [docs/BUILD.md](docs/BUILD.md) for stage details and cache use.

## Pins

Every source is pinned by full commit SHA in `pins.env`. The workflow reads that file; it does not accept branch names as build inputs.

| Source | Ref | Pin | State |
|---|---|---|---|
| crDroid SM6375 kernel | `14.0` | `42e99ef7fcd885b2e8c2ebbc7e0c700f1294c52d` | Provisional, reports 5.4.283 |
| BakaSU | `main` | `8b98ae9133db451b18069e162fd888742f7d2dd3` | Pinned, SUSFS 2.4.0 sync |
| SUSFS | `kernel-5.4` | `76affd70abf61d77feb0a132f61365d6848505df` | Pinned |
| AnyKernel3 | `master` | `41f04bdb4ee30a44e429c2c1131d5e8bb32b15f1` | Pinned |
| Android clang 6877366 | `11.0` | `730a4d0dc0bad4a69ce02382daecdebc126c0a7c` | Pinned, clang 11.0.2 |

`make verify-pins` validates that every SHA in `pins.env` is present, not `UNPINNED` and a full lowercase 40-character commit. After `make fetch`, `make verify-checkouts` checks every checkout under `work/` and confirms that the toolchain reports clang 11.0.2.

See [docs/PINS.md](docs/PINS.md) for the pin format, update procedure and the kernel pin blocker.

## Repository layout

```
.github/workflows/   build and CI workflows
anykernel/           AnyKernel3 packaging script
configs/             ABI baseline, stock config, vendor symbol manifest and SUSFS fragment
docs/                build, install, rollback, ABI, pins, FAQ, architecture and ADRs
patches/             kernel-side patches applied after the SUSFS backport
pins.env             pinned repositories and commit SHAs
scripts/             pipeline scripts and shared libraries
tests/run.sh         config parser and pin tests
Makefile             stage entry points
work/                fetched sources and build output, ignored
dist/                packages and checksums, ignored
```

## Rollback

The fastest rollback is to boot the other slot:

```
fastboot getvar current-slot
fastboot --set-active=b
fastboot reboot
```

Use `a` when the current slot is `b`. If neither slot boots, restore a known-good `boot` image for the installed ROM. A boot image change does not wipe data. See [docs/ROLLBACK.md](docs/ROLLBACK.md).

## ABI gate

`make gate` refuses to publish an image unless all of these match `configs/abi-baseline.json`:

- kernel release string and `linux_banner`
- `CONFIG_LTO_CLANG`, `CONFIG_CFI_CLANG` and `CONFIG_MODVERSIONS`
- `CONFIG_KALLSYMS_ALL` and `CONFIG_LOCALVERSION`
- the pinned kernel SHA
- `vermagic` from a built module
- vendor symbol CRCs from `configs/vendor-symvers.json`

The vendor modules are built against the stock 5.4.259 QGKI kernel. A rebuilt kernel that changes the release string, LTO/CFI layout or modversions can boot and then lose Wi-Fi, audio, camera or touch. The gate treats that as a failure, not a warning. See [docs/ABI.md](docs/ABI.md).

## What SUSFS does not fix

SUSFS hides mounts and paths at kernel level. It does not change the ROM identity, the crDroid `ro.crdroid.*` properties, the stock `su` and `adbroot` SELinux policy, the unlocked bootloader or the Play Integrity keybox. Its SELinux hide covers the KernelSU-specific types; policy edges for the ROM's own `su` and `adbroot` types are part of the ROM and remain visible. DEVICE integrity still depends on an approved keybox. Passing a detector is not the same as a certified device.

BakaSU ships SUSFS support in the manager. The kernel still needs the SUSFS kernel patchset and `CONFIG_KSU_SUSFS`.

## Credits

- crDroid Android for the SM6375 kernel source
- BakaSU for the KernelSU fork with non-GKI and SUSFS support
- simonpunk for SUSFS
- osm0sis and the AnyKernel3 contributors
- KernelSU for the upstream root manager
- AOSP for the clang 6877366 prebuilt

## License

The repository is GPL-2.0; see `LICENSE`. BakaSU and SUSFS are GPL-3.0, and AnyKernel3 combines BSD-3-Clause scripts with GPL-3.0 binaries. See [THIRD_PARTY.md](THIRD_PARTY.md) before redistributing a package.
