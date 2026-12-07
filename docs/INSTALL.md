# Install

## What the package is

`dist/moonstone-susfs-<version>-ak3.zip` is an AnyKernel3 kernel package. It replaces the kernel in the active `boot` slot and keeps the installed ramdisk.

It is not a KernelSU module. Do not install it from the KernelSU manager's Modules screen. That screen installs modules into the mounted system; it does not flash a boot image.

## Requirements

- POCO X5 5G or Redmi Note 12 5G (`moonstone` / `stone`).
- crDroid 10.11 on Android 14, any 5.4 QGKI kernel. This package installs `5.4.283~positron`.
- Unlocked bootloader.
- `adb` and `fastboot` working on the host.
- A recovery or a kernel manager that can flash AnyKernel3 zips.
- A known-good boot image for the current slot, and a second slot that boots.
- A build that passed `make gate`. Do not flash a build that failed the gate.

## Before flashing

1. Back up the current boot image for both slots.
2. Confirm the other slot boots before changing the active one.
3. Confirm the ROM build and the kernel baseline match. A package built for a different ROM base can boot and still break vendor modules.
4. Keep the previous zip or boot image available for rollback.

## Flash from a recovery

1. Boot the recovery.
2. Sideload or install the zip:

```
adb sideload dist/moonstone-susfs-<version>-ak3.zip
```

3. Reboot to system.

AnyKernel3 checks `ro.product.device` against `moonstone` and `stone`, dumps the active boot slot, replaces the kernel and writes the slot back. It preserves the ramdisk.

## Flash from a kernel manager

1. Open a kernel manager that supports AnyKernel3 zips.
2. Select `dist/moonstone-susfs-<version>-ak3.zip`.
3. Flash and reboot.

Do not extract the zip and do not flash `Image` directly with `fastboot flash boot`. The package needs the AnyKernel3 flow to patch the installed ramdisk and the correct slot.

## First boot

Check the release and root:

```
uname -r
su -c id
```

`uname -r` should report the release the build was gated against, not a different branch. Confirm SUSFS is active in the BakaSU manager.

Then check, in order:

- Wi-Fi
- audio and calls
- camera
- touch
- mobile data
- Bluetooth
- fingerprint

A boot with a missing subsystem is a failed install for this project, even if the UI starts.

## If it does not boot

Switch to the other slot:

```
fastboot getvar current-slot
fastboot --set-active=b
fastboot reboot
```

Use `a` when the current slot is `b`. If neither slot boots, restore a known-good boot image. See [ROLLBACK.md](ROLLBACK.md).

## Reporting a result

Include:

- `uname -r`
- the build's `build-info.json`
- the ROM build and Android version
- the slot used
- what works and what does not
- `logcat` and `dmesg` for a boot or module failure

Do not attach a keybox or any attestation material.
