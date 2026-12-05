# Rollback

## Slot switch

The fastest rollback is to boot the other slot.

```
fastboot devices
fastboot getvar current-slot
fastboot --set-active=b
fastboot reboot
```

Use `a` instead of `b` when the current slot is `b`.

## Boot image restore

When both slots are unusable, restore a known-good boot image.

```
fastboot flash boot_a boot_a_stock.img
fastboot --set-active=a
fastboot reboot
```

The boot image must match the installed ROM and kernel ABI.

## Data

A boot image change does not wipe data. Do not run `fastboot -w` or a factory reset unless you intend to lose it.
