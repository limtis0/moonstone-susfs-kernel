# Changelog

## Unreleased

- The kernel source is one integration commit on the fork instead of a patch queue applied to a branch head. `pins.env` gains `KERNEL_BASE_SHA` (the two-parent merge of crDroid 14.0 and Linux 5.4.302) and `KERNEL_REF` (the `moonstone-<kernel>-r<n>` tag); `KERNEL_SHA` is the integration commit. The merge base carries no generated content.
- `scripts/integrate.sh` has two modes: `--check` verifies the pinned commit and writes nothing, `--create [--expect SHA]` rebuilds it with a fixed identity, the base commit date, and `Base:`/component/`Patch-SHA256` trailers. The commit SHA is reproducible from the pinned inputs. `make integrate-create` exposes it; `make integrate` and `make verify-integration` verify only, and `make repro-integration` rebuilds it in a scratch worktree and compares the SHA.
- BakaSU `kernel/` and WireGuard `src/` are vendored into the integration commit with `git archive` as real files. There is no `KernelSU/` clone and no `drivers/kernelsu` symlink, so the integration commit exports cleanly.
- The build compiles `git archive "$KERNEL_SHA"` extracted into `work/src` with `O=work/out`, and refuses a source tree that is a git checkout. The kernel release no longer carries a `/<sha>` suffix. `work/out/.moonstone-source` records the commit, its tree and the source path, and a mismatch wipes the output directory.
- The ABI gate compares the release and vermagic exactly, checks the build stamp against the pinned commit, and no longer accepts a git suffix. `configs/abi-baseline.json` names the merge base; its `kernel_release` and `vermagic` are re-recorded from the first export build of the integration commit.
- Packaging stages AnyKernel3 from `git archive` into `work/ak3-stage`, so the pinned checkout stays clean, and `build-info.json` records `kernel_base_sha`.
- `scripts/fetch.sh` clones the kernel at depth 2 so `HEAD^` exists, fetches the SUSFS backport itself, and refuses a dirty checkout instead of resetting it. `scripts/fetch-susfs-backport.sh` is removed.
- `scripts/verify-pins.sh` enforces the commit, the tag, the clean tree, the parent, the trailers and the patch hashes. `make all` runs `verify-integration` before `build`, `gate` before `package`, and `.github/workflows/build.yml` runs the gate and the reproduction.
- `.github/workflows/pins.yml` runs verify-pins, fetch, verify-checkouts, verify-integration and repro-integration when `pins.env`, `patches/`, `scripts/` or `configs/` change. `patches/kernel/*.patch` is part of the ccache key.
- Tests cover the integration message, the parent, tag and clean checks, and an end-to-end `--create`/`--check`/reproduction lifecycle in temporary repositories.
- `docs/PINS.md`, `docs/ABI.md`, `docs/BUILD.md`, `docs/ARCHITECTURE.md`, `README.md` and `THIRD_PARTY.md` describe the integration commit, the export build and the release steps.
- SUSFS backport `588f567`: `do_proc_readlink()` frees the spoofed-name page with `free_page()` instead of `kfree()`; the dead Samsung `CONFIG_FASTUH_KDP` branch is removed.
- `v5.4.302-merge`: `qcom_glink_rx_close_ack()` restores the TX wakeup, and `socinfo` no longer leaks the devm `soc_id` or registers a NULL one.

- ABI baseline re-baselined to the shipped kernel: `5.4.283~positron`, `42e99ef7f`, vermagic `5.4.283~positron SMP preempt mod_unload modversions aarch64`.
- The stock `5.4.259` vendor modules cannot load into this kernel and are not used; three config symbols are modules, all TCP congestion controls. The 1,485 vendor symbol CRCs stay a report.
- `docs/ABI.md`, `docs/PINS.md`, `docs/FAQ.md`, `docs/BUILD.md`, `docs/INSTALL.md`, `docs/ROLLBACK.md` and ADR 0003 rewritten to describe the kernel pair instead of an unpublishable stock source.
- The gate reads vermagic from `Image` instead of a built module, and `make all` runs it before packaging. `make verify-pins` validates every `*_SHA` in `pins.env`, not a fixed list.

## 0.3.0

- WireGuard `v1.0.20220627` built into the kernel from `wireguard-linux-compat`.
- BBR, `fq` and `fq_codel` available as runtime opt-in; cubic remains the default.
- bq25890 `charge_control_start_threshold` / `charge_control_end_threshold` for 80/75% charging, with battery-capacity notifier and stop/start workqueue.

## 0.2.0

- SUSFS 2.4.0 for Linux 5.4 through the pinned `limtis0/susfs-240-qgki54` backport: core, eight KernelSU hook sites, SELinux hide and AVC spoofing, build-time kallsyms removal and `/proc/cmdline` spoofing.
- `ksu_susfs` 2.4.0 userspace CLI as a static arm64 binary.
- SELinux hide covers the context oracle, access query, status page and hidden-type `setxattr`; hidden types fail at the same stage as unknown types.
- BakaSU pinned to `main` at `8b98ae91`.
- Boot image packing places the kernel at the first page boundary (4096), fixing bootloader rejection caused by the earlier 1580-byte offset.
- USB peripheral recovery reconciles cable and power-supply events and replays after `usb_data_enabled`, replacing the 20-second one-shot timer.
- AnyKernel3 packaging with `build-info.json` and SHA-256 checksums; `scripts/package-boot.sh` adds a byte-exact boot image round-trip check.
- ABI gate for kernel release, `linux_banner`, required config, kernel SHA and module vermagic; vendor CRC gate covers 1,485 symbols from 39 QGKI modules.
- `tests/device-check.sh` verifies the kernel, KernelSU and SUSFS surfaces; tests cover config parsing, pin validation and boot image repacking.
- CI runs lint and tests with SHA-pinned actions; kernel builds are manual.
