# Install

## Package

`dist/moonstone-susfs-<version>-ak3.zip` is an AnyKernel3 package.

It checks for `moonstone` or `stone`, patches the active `boot` slot, and keeps the existing ramdisk.

## Before flashing

- Keep a known-good boot image for the current slot.
- Confirm the other slot boots.
- Confirm the bootloader is unlocked.
- Confirm ADB and fastboot work.

## Flash from the root manager

Install the zip from the KernelSU manager. Do not extract it.

## Flash from a recovery

Sideload or install the zip from the recovery. The package uses the standard AnyKernel3 flow.

## First boot

Verify:

```
uname -r
su -c id
lsmod
```

Then check Wi-Fi, audio, camera, touch, calls and mobile data.

## When the build does not boot

Switch to the other slot:

```
fastboot --set-active=b
fastboot reboot
```

Replace `b` with the slot that holds the known-good image.
