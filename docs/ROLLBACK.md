# Rollback

## Slot switch

The fastest rollback is to boot the other slot. It does not need a host-side image.

```
fastboot devices
fastboot getvar current-slot
fastboot --set-active=b
fastboot reboot
```

Use `a` when the current slot is `b`.

This only works when the other slot contains a bootable kernel and ramdisk. Check that before flashing anything, not after a bootloop.

## Restore a boot image

When neither slot boots, restore a known-good boot image for the installed ROM.

```
fastboot flash boot_a boot_stock.img
fastboot --set-active=a
fastboot reboot
```

Replace `boot_a` with `boot_b` when restoring slot `b`.

The image must match the installed crDroid build and the stock 5.4.259 kernel family. A boot image from another ROM version can boot and then fail to load vendor modules.

## Restore from a recovery

If the recovery can mount the data partition and flash images, restore the backed-up boot image from there. Use the same slot that was working before the change.

## What not to do

- Do not run `fastboot -w` or a factory reset to fix a kernel problem. It wipes data and does not restore the boot image.
- Do not flash a boot image from a different device, ROM version or Android release.
- Do not flash only one slot and then switch to the other without checking it.
- Do not keep flashing a package that failed `make gate`; the mismatch will still be there.

## Data

A boot image change does not wipe data. User data survives slot switches and boot image restores as long as the data partition and encryption keys are intact.

If the device asks for a password or reports a corrupted data partition after a rollback, stop and restore the boot image that matches the ROM before trying anything else.
