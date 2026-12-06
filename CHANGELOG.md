# Changelog

All notable changes to this project are recorded here. The format follows Keep a Changelog; versions use semantic versioning once releases exist.

## [0.2.0] - Unreleased

### Added

- SUSFS 2.4.0 for 5.4, consumed from the pinned `limtis0/susfs-240-qgki54` backport: core 2.4.0, the eight KernelSU hook sites, SELinux hide and AVC spoofing, build-time kallsyms removal and `/proc/cmdline` spoofing.
- SELinux hide covers the context oracle, the access query, the status page and hidden-type `setxattr`, and rejects a hidden type at the same stage as an unknown type.
- `ksu_susfs` 2.4.0 userspace CLI, built reproducibly as a static arm64 binary.
- `tests/device-check.sh` verifies the kernel, KernelSU and SUSFS surfaces on a connected device.
- ABI gate for kernel release, `linux_banner`, required config, kernel SHA and module vermagic.
- Vendor module CRC gate using 1,485 symbols from 39 stock QGKI modules.
- AnyKernel3 packaging with `build-info.json` and SHA-256 checksums.
- `scripts/package-boot.sh` for a fastboot boot image, with a byte-exact template round-trip check.
- Build and CI workflows with SHA-pinned actions, toolchain and ccache caches, and a tag-only release job.
- Tests for the config parser and pin mismatch handling.
- Documentation for build, install, rollback, ABI, pins, architecture and decisions.

### Fixed

- Boot image packing: the kernel is placed at the first page boundary (4096), matching the stock and previously working images. The earlier packer wrote it immediately after the 1580-byte header, and the bootloader rejected those images in under a second with no kernel log.
- USB peripheral recovery replaces the one-shot `HACK(coldboot-usb)` timer. Cable events are no longer discarded while `usb_data_enabled` is off, and a bounded replay runs after the HAL enables data, so enumeration works at boot and during use.
- The backport series carries the eighth inline hook, `ksu_handle_vfs_fstat`, required by BakaSU `main`.

### Changed

- BakaSU is pinned to `main` at `8b98ae91`, the revision synchronised with SUSFS 2.4.0.
- Install instructions use a recovery or kernel manager; the package is not installed through the KernelSU module installer.
- The build defaults to `JOBS=2` because full LTO and CFI are memory-heavy.
- The retired SUSFS 1.5.5 patch is removed.

### Validated

- Slot `a` boots on hardware with BakaSU main, SUSFS 2.4.0 and SELinux hide under full LTO and CFI.
- `tests/device-check.sh` reports 8 passed, 0 failed, 0 skipped.
- `ksu_susfs show version` reports `v2.4.0`; `/proc/kallsyms` exposes no KSU or SUSFS names; the cmdline spoof round-trips.
- SELinux stays enforcing with no AVC denials from the hidden paths.

### Known blockers

- The kernel pin is the crDroid `14.0` head at 5.4.283, not the stock 5.4.259-qgki-g3ad529ef5970; the ABI baseline still has `kernel_sha` set to `UNPINNED`.
- The ABI gate fails until the exact 5.4.259 source commit is pinned in `pins.env` and `configs/abi-baseline.json`.
- The SUSFS port was written against 5.4.283 and must be re-checked against 5.4.259.
- No release artifact or tag exists.
