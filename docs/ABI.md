# ABI

The stock kernel is a Qualcomm QGKI 5.4 build with:

```
CONFIG_LTO_CLANG=y
CONFIG_CFI_CLANG=y
CONFIG_MODVERSIONS=y
CONFIG_LOCALVERSION="-qgki"
CONFIG_KALLSYMS_ALL=y
```

Vendor modules are built against that kernel. A rebuilt kernel must keep the same release string, the same modversions, and a compatible CFI and LTO layout, or the modules will refuse to load.

## Capture the stock baseline

From a booted stock kernel:

```
adb shell su -c 'zcat /proc/config.gz' > stock.config
adb shell su -c 'cat /proc/version'
adb shell su -c 'for f in /vendor/lib/modules/*.ko; do modinfo -F vermagic "$f"; break; done'
```

Store the values in `configs/abi-baseline.json`.

## Gate

`scripts/abi-gate.sh` checks:

- `kernel_release`
- `linux_banner`
- `CONFIG_LTO_CLANG`
- `CONFIG_CFI_CLANG`
- `CONFIG_MODVERSIONS`
- `CONFIG_KALLSYMS_ALL`
- `CONFIG_LOCALVERSION`
- `vermagic` from a built module, when a module exists

A failed gate means the image is not published.

## Symptom map

| Symptom | Likely cause |
|---|---|
| Boots, no Wi-Fi | module vermagic or CFI mismatch |
| Boots, no audio | module ABI mismatch |
| Boots, no camera | module ABI mismatch |
| Bootloop before UI | kernel release or LTO/CFI mismatch |
| KernelSU missing | `CONFIG_KSU` not enabled or patch not applied |
| SUSFS missing | `CONFIG_KSU_SUSFS` not enabled or patch not applied |
