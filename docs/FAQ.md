# FAQ

## Does SUSFS fix Play Integrity DEVICE?

No. DEVICE depends on the keybox and on hardware-backed proof of a locked, certified device. SUSFS hides mounts and paths; it does not change attestation.

## Does SUSFS clear Duck Detector?

It can hide mount and path traces at kernel level. It does not change the crDroid identity, the `ro.crdroid.*` properties, the stock `su` and `adbroot` SELinux policy, or an unlocked bootloader.

## Why not commit a boot image?

The boot image contains the device ramdisk. AnyKernel3 patches the existing ramdisk on the device, which keeps the repository free of device-specific and proprietary data.

## Why is the ABI gate mandatory?

A kernel can boot and still lose Wi-Fi, audio, camera or touch because the vendor modules no longer match. The gate refuses to publish that image.

## Why BakaSU and not upstream KernelSU?

Upstream KernelSU dropped non-GKI support at v1.0. BakaSU is a KernelSU fork with non-GKI support and the SUSFS patchset targets that kernel family.

## Can I use another 5.4 kernel source?

Yes, but keep `moonstone_defconfig` and the stock ABI settings. Any source change that alters LTO, CFI, modversions or the localversion must be reflected in `configs/abi-baseline.json` and tested.
