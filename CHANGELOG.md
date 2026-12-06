# Changelog

All notable changes to this project are recorded here. The format follows Keep a Changelog; versions use semantic versioning once releases exist.

## [0.1.0] - Unreleased

### Added

- Pinned-source pipeline driven by `pins.env` and full commit SHAs.
- BakaSU integration for the 5.4 non-GKI SM6375 kernel.
- SUSFS `kernel-5.4` integration with the `susfs-5.4.283-port.patch` port.
- SUSFS 2.4.0 for 5.4, consumed from the pinned `limtis0/susfs-240-qgki54` backport: core 2.4.0, the seven KernelSU hook sites and this device's USB cold-boot hack.
- `ksu_susfs` 2.4.0 userspace CLI, built reproducibly as a static arm64 binary.
- SELinux hide and AVC log spoofing assessment, with an uncompiled draft patch.
- ABI gate for kernel release, `linux_banner`, required config, kernel SHA and module vermagic.
- Vendor module CRC gate using 1,485 symbols from 39 stock QGKI modules.
- AnyKernel3 packaging with `build-info.json` and SHA-256 checksums.
- `scripts/package-boot.sh` for a fastboot boot image, with a byte-exact template round-trip check.
- Build and CI workflows with SHA-pinned actions, toolchain and ccache caches, and a tag-only release job.
- Tests for the config parser and pin mismatch handling.
- Documentation for build, install, rollback, ABI, pins, architecture and decisions.

### Fixed

- Boot image packing: the kernel is placed at the first page boundary (4096), matching the stock and previously working images. The earlier packer wrote it immediately after the 1580-byte header, and the bootloader rejected those images in under a second with no kernel log.
- BakaSU pinned to `main` (8b98ae91), the revision synchronised with SUSFS 2.4.0.
- USB peripheral recovery replaces the one-shot `HACK(coldboot-usb)` timer. Cable events are no longer discarded while `usb_data_enabled` is off, and a bounded replay runs after the HAL enables data, so enumeration works at boot and during use.
- The backport series now carries the eighth inline hook, `ksu_handle_vfs_fstat`, required by BakaSU `main`.

### Changed

- Install instructions use a recovery or kernel manager; the package is not installed through the KernelSU module installer.
- The build defaults to `JOBS=2` because full LTO and CFI are memory-heavy.

### Known blockers

- The kernel pin is the crDroid `14.0` head at 5.4.283, not the stock 5.4.259-qgki-g3ad529ef5970; the ABI baseline still has `kernel_sha` set to `UNPINNED`.
- The ABI gate fails until the exact 5.4.259 source commit is pinned in `pins.env` and `configs/abi-baseline.json`.
- The SUSFS port was written against 5.4.283 and must be re-checked against 5.4.259.
- No gated image has been booted on `moonstone`; Wi-Fi, audio, camera, touch, calls and mobile data are unverified.
- No release artifact or tag exists.
