# FAQ

## Why is there no release yet?

The ABI gate fails. The current branch reports Linux 5.4.283, while the stock kernel is 5.4.259-qgki-g3ad529ef5970. Releasing a 5.4.283 build would ship a kernel whose vendor modules are not the ones the ROM was built against. The exact 5.4.259 source commit has to be pinned first.

## Why does the build fail today?

Not because of the build scripts. `make gate` stops on the kernel release and banner checks because `pins.env` points at the `14.0` head, which is 5.4.283. See [PINS.md](PINS.md) and [ABI.md](ABI.md).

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

A kernel can boot and still lose Wi-Fi, audio, camera or touch because the vendor modules no longer match. The gate refuses to publish that image. A red gate is cheaper than a broken phone.

## Is 5.4.283 close enough to 5.4.259?

No. The release string, module version CRCs and LTO/CFI layout are part of the ABI. A nearby version is still a different ABI.

## Why `JOBS=2`?

The build uses full LTO and CFI. Linking is memory-heavy, and `JOBS=4` on a 16 GB host commonly ends in an OOM kill. Use `JOBS=1` on a smaller host; raise it only with enough RAM.

## Can I use another 5.4 kernel source?

Only if it produces the stock release, vermagic and required config values. Any source change that alters LTO, CFI, modversions or the localversion must be reflected in `configs/abi-baseline.json` and tested on the device.

## Does this work on other SM6375 devices?

No. The package checks for `moonstone` or `stone` and the defconfig and ABI baseline are specific to this device and ROM. A different device needs its own defconfig, baseline and boot handling.

## Can I relock the bootloader after installing this?

No. A custom kernel and root require an unlocked bootloader. Relocking with a non-stock image can brick the device or wipe data.

## Where do I report a bug?

Use the repository's private security advisory for a security issue. For a normal bug, open an issue with `build-info.json`, `uname -r`, the ROM build and the slot used. Do not attach a keybox or personal data.
