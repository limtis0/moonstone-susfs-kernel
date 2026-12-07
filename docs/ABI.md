# ABI

## Why the ABI matters

The stock kernel is a Qualcomm QGKI 5.4 build:

```
CONFIG_LTO_CLANG=y
CONFIG_CFI_CLANG=y
CONFIG_MODVERSIONS=y
CONFIG_LOCALVERSION="-qgki"
CONFIG_KALLSYMS_ALL=y
```

The vendor modules in `/vendor/lib/modules` are built against that exact kernel. A rebuilt kernel must keep the same release string, the same module version CRCs and a compatible LTO and CFI layout, or the modules refuse to load.

A kernel that boots and then has no Wi-Fi, audio, camera or touch has failed the ABI, even though the UI started.

## Baseline

`configs/abi-baseline.json` records:

```json
{
  "kernel_release": "5.4.259-qgki-g3ad529ef5970",
  "kernel_sha": "<the same SHA as KERNEL_SHA in pins.env>",
  "vermagic": "5.4.259-qgki-g3ad529ef5970 SMP preempt mod_unload modversions aarch64",
  "required_config": {
    "CONFIG_LTO_CLANG": "y",
    "CONFIG_CFI_CLANG": "y",
    "CONFIG_MODVERSIONS": "y",
    "CONFIG_KALLSYMS_ALL": "y",
    "CONFIG_LOCALVERSION": "\"-qgki\""
  }
}
```

The kernel SHA in the baseline and `pins.env` must match. A baseline that describes a different source than the one being built is a failure, not a configuration option.

## Capture the stock baseline

From a booted stock ROM with root:

```
adb shell su -c 'zcat /proc/config.gz' > stock.config
adb shell su -c 'uname -r'
adb shell su -c 'cat /proc/version'
```

Pull one vendor module and read its vermagic on the host:

```
adb pull /vendor/lib/modules/<module>.ko
modinfo -F vermagic <module>.ko
```

Store the release, vermagic and required config values in `configs/abi-baseline.json`.

## Gate checks

`scripts/abi-gate.sh` checks, in order:

1. The kernel checkout `HEAD` matches `KERNEL_SHA` and the baseline `kernel_sha`.
2. Every `required_config` value matches the built `.config`.
3. `make kernelrelease` equals `kernel_release`.
4. `linux_banner` in `Image` contains `kernel_release`.
5. A built module's `vermagic` contains the baseline vermagic.

Any mismatch exits non-zero. `make package` is not reached, so no zip and no release are produced.

## Vendor CRC gate

`vermagic` is necessary but not sufficient under `CONFIG_MODVERSIONS`. Each vendor module records the CRC of every kernel symbol it imports. `configs/vendor-symvers.json` records those CRCs for the stock 5.4.259 QGKI modules.

`scripts/abi-symvers.sh` compares the manifest with `out/Module.symvers`:

- any CRC mismatch fails the gate;
- at least 100 matching symbols are required;
- missing symbols are reported, because a vendor module can import from another vendor module.

The manifest currently contains 1,485 symbols from 39 QGKI modules. Regenerate it only from the matching stock ROM:

```
python3 scripts/tools/extract-vendor-symvers.py /path/to/vendor/modules \
    --output configs/vendor-symvers.json \
    --label "stock 5.4.259-qgki /vendor/lib/modules" \
    --vermagic "5.4.259-qgki-g3ad529ef5970"
```

The manifest is ABI metadata, not source. Do not commit the vendor `.ko` files.

## Current status

The current crDroid `14.0` head reports 5.4.283. The stock kernel is 5.4.259-qgki-g3ad529ef5970, and the baseline still carries `kernel_sha` as `UNPINNED`. The release string, banner and vermagic checks fail by design.

The exact source commit that produced the stock kernel is not pinned yet. Until it is, the only honest state is a red gate. See [PINS.md](PINS.md) for how to identify the commit and update the pin.

## Symptom map

| Symptom | Likely cause |
|---|---|
| Boots, no Wi-Fi | Module vermagic, modversions or CFI mismatch |
| Boots, no audio | Module ABI mismatch or missing vendor module load |
| Boots, no camera | Module ABI mismatch |
| Bootloop before UI | Kernel release, LTO or CFI mismatch |
| KernelSU missing | `CONFIG_KSU` not enabled or the BakaSU tree not wired into `drivers/kernelsu` |
| SUSFS missing | `CONFIG_KSU_SUSFS` not enabled or the SUSFS patch not applied |
| Gate fails on `kernelrelease` | Kernel source is not the pinned 5.4.259 tree |
| Gate fails on `CONFIG_*` | Fragment or defconfig changed a baseline option |

## Rules

- Do not disable the gate to publish a build.
- Do not edit the baseline to match a convenient build; edit the source pin or the config.
- Do not fake `CONFIG_LOCALVERSION` to match the stock string without matching the source.
- Re-capture the baseline only when the ROM or stock kernel changes, and record why in the commit.
- A green gate is necessary but not sufficient; the image still has to boot and pass the device checks in [INSTALL.md](INSTALL.md).
