# ABI

## Scope

This fork ships as a pair: crDroid 14.0 for `stone` plus its own Linux 5.4 QGKI kernel. ABI compatibility means the gate describes **that pair**, not the stock `5.4.259` kernel.

The stock kernel's vendor modules cannot be reproduced: commit `3ad529ef5970` was never published, and the vendor tree ships 44 modules plus 45 ramdisk modules built against it with `CONFIG_MODVERSIONS` and vermagic `5.4.259-qgki-g3ad529ef5970`. With `CONFIG_MODULE_FORCE_LOAD` off, those modules cannot load into a rebuilt kernel.

They are not needed. This kernel carries its drivers built in: of 4,500+ config symbols exactly three are modules.

```
CONFIG_TCP_CONG_BIC=m
CONFIG_TCP_CONG_WESTWOOD=m
CONFIG_TCP_CONG_HTCP=m
```

Wi-Fi, Bluetooth, audio, camera, touch, sensors, USB, charging and exFAT are `=y`. The hardware matrix on the device passed with `lsmod` empty, which is the proof that no vendor module is required.

## Baseline

`configs/abi-baseline.json`:

```json
{
  "kernel_release": "5.4.283~positron",
  "kernel_sha": "5ca054ef75ec1f5edcf40bd69c816a38c827a6c7",
  "vermagic": "5.4.283~positron SMP preempt mod_unload modversions aarch64",
  "required_config": {
    "CONFIG_LTO_CLANG": "y",
    "CONFIG_CFI_CLANG": "y",
    "CONFIG_CFI_CLANG_SHADOW": "y",
    "CONFIG_MODULES": "y",
    "CONFIG_MODVERSIONS": "y",
    "CONFIG_MODULE_UNLOAD": "y",
    "CONFIG_PREEMPT": "y",
    "CONFIG_SMP": "y",
    "CONFIG_KALLSYMS_ALL": "y",
    "CONFIG_LOCALVERSION": "\"-qgki\"",
    "CONFIG_LOCALVERSION_AUTO": "y"
  }
}
```

`kernel_sha` must equal `KERNEL_SHA` in `pins.env`. `~positron` comes from `localversion` in the kernel tree, so the release string follows the source, not a hand-written string.

`kernel_release` and `vermagic` are recorded from the export build of the pinned commit. The kernel pin is the integration commit; the last build recorded here is the `5.4.283` release (`42e99ef7f`). The pin now names the `5.4.302` merge base, so both values are re-recorded from the first export build of the integration commit before a release; [PINS.md](PINS.md) carries that step.

## Export build

`setlocalversion` appends `/<short sha>` in any git checkout, and the suffix is not `-dirty`: it advertises a commit even when the tree differs from it. The baseline records the release without a suffix, so the build input is `git archive "$KERNEL_SHA"` extracted into `work/src`, never a checkout. `scripts/build.sh` writes `work/out/.moonstone-source` with the commit, its tree and the source path; the gate reads that stamp.

## Gate checks

`scripts/abi-gate.sh`:

1. the baseline `kernel_sha` equals `KERNEL_SHA` in `pins.env`;
2. `work/out/.moonstone-source` records `KERNEL_SHA` and its tree, and `work/src` has no `.git`;
3. every `required_config` value matches the built `.config`;
4. the real `linux_banner` in `Image` (`Linux version <release>`, not the `Linux version %s` format string) carries exactly `kernel_release`; a `/<sha>` suffix fails;
5. `make kernelrelease` in `work/src` reports exactly `kernel_release`;
6. the `vermagic` string embedded in `Image` equals the baseline vermagic exactly; when a `.ko` exists, its `modinfo` vermagic must also equal the image string.

`make all` runs `gate` before `package`; any mismatch exits non-zero before a package is written.

## Vendor CRC report

`configs/vendor-symvers.json` holds 1,485 exported-symbol CRCs from 39 stock `5.4.259` modules. Rebuild it from the stock modules with `scripts/tools/extract-vendor-symvers.py <module_dir> --label "stock 5.4.259-qgki /vendor/lib/modules" --vermagic 5.4.259-qgki --output configs/vendor-symvers.json`; the tool reads the ELF `__versions` section. `scripts/abi-symvers.sh` compares the manifest with the build's `Module.symvers`:

```
1485 vendor symbols
1219 matched
263 mismatched
3 missing
```

The three missing symbols are `switch_dev_register`, `switch_dev_unregister` and `switch_set_state`, which this config does not build. The mismatch is expected and permanent, because the module set is not used. The script reports and exits zero; it is a diagnostic, not a release gate. `ABI_STRICT=1` makes it fail on any mismatch, and `ABI_MIN_MATCHED` sets the minimum match count checked under `ABI_STRICT=1`. If a future feature needs one of those modules, that is the point where the CRC report becomes a blocker, and the honest fix is source for the vendor module, not a patched CRC.

## Do not

- Do not force-load stock modules with `insmod -f`; `CONFIG_MODULE_FORCE_LOAD` is off and the CRCs would lie about struct layout.
- Do not patch CRCs to match.
- Do not ship a ROM whose boot image mixes this kernel with the stock `5.4.259` module set and then claim module support.
- Do not build from a git checkout and package the result; the release would carry an `/<sha>` suffix.
- Do not edit the baseline to make a build pass; change the source pin or the config and record why.

## Symptom map

| Symptom | Cause |
|---|---|
| Boots, no Wi-Fi or audio | Driver not built in for this device config |
| Bootloop before UI | Kernel release, LTO or CFI mismatch |
| `insmod` errors in `dmesg` | Stock `5.4.259` module against this kernel |
| KernelSU missing | `CONFIG_KSU` off or BakaSU not wired into `drivers/kernelsu` |
| SUSFS missing | `CONFIG_KSU_SUSFS` off or the backport not applied |
| Gate fails on `kernelrelease` | `localversion` or `pins.env` changed |
| Gate fails on the release or vermagic | Baseline not re-recorded after a kernel base change |
| Gate fails on the build stamp | `work/out` came from another commit or a checkout |
| Gate fails on `CONFIG_*` | Fragment or defconfig changed a baseline option |
