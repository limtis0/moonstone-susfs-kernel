# 0001: BakaSU with SUSFS

- Status: Accepted
- Date: 2026-12-05

## Context

The device is a 5.4 QGKI kernel, not a GKI kernel. Upstream KernelSU dropped non-GKI support at v1.0. BakaSU is a KernelSU fork that keeps 5.4 non-GKI support and ships SUSFS support in its manager. The kernel still needs the SUSFS kernel patchset and the matching `CONFIG_KSU_SUSFS` options.

## Decision

Build the root manager from BakaSU, pinned to `v4.2.0-rc3` at a full commit SHA, and integrate the SUSFS `kernel-5.4` patchset into the kernel tree. Do not use upstream KernelSU for this device.

## Consequences

- BakaSU provides the manager and the non-GKI kernel hooks; SUSFS provides the kernel-side hiding.
- The integration depends on BakaSU's `kernel/setup.sh` and on a patch port that must be re-checked whenever BakaSU or the kernel moves.
- BakaSU is GPL-3.0. Redistribution has to keep its source and license available.
- A BakaSU release-candidate tag is a moving risk; the commit SHA, not the tag name, is the build authority.
