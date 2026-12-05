# 0002: AnyKernel3 packaging

- Status: Accepted
- Date: 2026-12-05

## Context

The boot image contains the device ramdisk and vendor data. Committing a boot image would mix proprietary device content into the repository, go stale with every ROM update and risk flashing the wrong slot. The project needs a package that replaces only the kernel and keeps the installed ramdisk.

## Decision

Ship an AnyKernel3 zip. The package checks for `moonstone` or `stone`, dumps the active `boot` slot, replaces the kernel and writes the slot back. The ramdisk is preserved. The zip is flashed from a recovery or a kernel manager, not from the KernelSU module installer.

## Consequences

- The repository contains no `boot.img` and no vendor ramdisk.
- The user must flash with a tool that understands AnyKernel3 zips.
- Slot handling is delegated to AnyKernel3, so the package must be tested on both slots.
- The KernelSU module installer cannot install this zip; it installs modules into the mounted system, not a boot image.
- AnyKernel3 scripts are BSD-3-Clause and its bundled binaries are GPL-3.0; both licenses travel with the zip.
