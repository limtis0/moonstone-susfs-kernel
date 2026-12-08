# FAQ

## Does the kernel match the stock vendor modules?

No. The vendor modules are built for `5.4.259-qgki-g3ad529ef5970`, whose source was never published. This kernel is `5.4.283~positron` and carries its drivers built in: only three config symbols are modules, all TCP congestion controls. See [ABI.md](ABI.md).

## Why does `make gate` describe 5.4.283 and not 5.4.259?

Because the gate describes the shipped pair. Pinning it to a kernel whose source does not exist would fail by construction. See [PINS.md](PINS.md).

## Is the zip a KernelSU module?

No. It is an AnyKernel3 package. Flash it from a recovery or a kernel manager, not from the KernelSU manager's Modules screen. The Modules screen installs systemless modules; it does not flash a boot image.

## Does SUSFS fix Play Integrity DEVICE?

No. DEVICE depends on an approved keybox and on hardware-backed proof from a certified, locked device. SUSFS hides mounts and paths; it does not change attestation. This project does not distribute keyboxes.

## Does SUSFS clear Duck Detector?

It can hide mount and path traces at kernel level. It does not change the crDroid identity, the `ro.crdroid.*` properties, the stock `su` and `adbroot` SELinux policy or an unlocked bootloader. A detector that looks at those still sees them.

## BakaSU has SUSFS built in. Why apply SUSFS patches?

BakaSU ships SUSFS support in the manager and in its KernelSU tree. The kernel still needs the SUSFS kernel patchset, `fs/susfs.c`, the include files and `CONFIG_KSU_SUSFS`. The manager alone cannot hide kernel mounts.

## Why BakaSU and not upstream KernelSU?

Upstream KernelSU dropped non-GKI support at v1.0. This device is a 5.4 non-GKI QGKI kernel. BakaSU is a KernelSU fork that keeps that support and carries SUSFS.

## Why not commit a boot image?

The boot image contains the device ramdisk and vendor data. AnyKernel3 patches the existing ramdisk on the device, so the repository stays free of device-specific and proprietary content, and the package does not go stale with every ROM update.

## Why is the ABI gate mandatory?

A kernel can boot and still differ from what the release describes. The gate compares the pinned source, the required config, the release string, the banner and the image vermagic with `configs/abi-baseline.json`; `make all` does not package a build that fails it.

## Does 5.4.283 break the stock vendor modules?

Those modules cannot load, and nothing needs them. This kernel is self-contained: only three config symbols are modules, and the hardware matrix passed with no module loaded. See [ABI.md](ABI.md).

## Why `JOBS=2`?

The build uses full LTO and CFI. Linking is memory-heavy, and `JOBS=4` on a 16 GB host commonly ends in an OOM kill. Use `JOBS=1` on a smaller host; raise it only with enough RAM.

## Can I use another 5.4 kernel source?

Only if it produces the baseline release and vermagic and the required config values in `configs/abi-baseline.json`, which describe this shipped kernel, not the stock `5.4.259` one. Any source change that alters LTO, CFI, modversions or the localversion must be reflected in the baseline and tested on the device.

## Does this work on other SM6375 devices?

No. The package checks for `moonstone` or `stone` and the defconfig and ABI baseline are specific to this device and ROM. A different device needs its own defconfig, baseline and boot handling.

## Can I relock the bootloader after installing this?

No. A custom kernel and root require an unlocked bootloader. Relocking with a non-stock image can brick the device or wipe data.

## Where do I report a bug?

Use the repository's private security advisory for a security issue. For a normal bug, open an issue with `build-info.json`, `uname -r`, the ROM build and the slot used. Do not attach a keybox or personal data.
