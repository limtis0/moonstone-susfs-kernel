# moonstone-susfs-kernel

A reproducible BakaSU with SUSFS kernel build for the POCO X5 5G and Redmi Note 12 5G (`moonstone` / `stone`), Qualcomm SM6375, Linux 5.4 QGKI, crDroid 10.11 Android 14. The kernel source is one pinned integration commit: the crDroid 14.0 tree merged with Linux 5.4.302 plus BakaSU, SUSFS 2.4.0, WireGuard and this device's patches. Every external source is pinned by commit SHA in `pins.env`, the build compiles an export of that commit, and the result is an AnyKernel3 zip that replaces only the kernel and keeps the installed ramdisk. The fork ships this image as the boot kernel of `limtis0/moonstone-crdroid`; the stock `5.4.259` image stays available for rollback. See [docs/ABI.md](docs/ABI.md).

## Build

```
git clone https://github.com/limtis0/moonstone-susfs-kernel.git
cd moonstone-susfs-kernel
make
```

`make` runs `verify-pins`, `fetch`, `verify-checkouts`, `verify-integration`, `build`, `gate` and `package`. Each stage also runs alone.

| Command | Effect |
|---|---|
| `make verify-pins` | Validate the pins in `pins.env` |
| `make fetch` | Clone the pinned sources into `work/` |
| `make verify-checkouts` | Check every checkout, the integration commit and clang |
| `make integrate` | Verify the integration commit; writes nothing |
| `make integrate-create` | Rebuild the integration commit on `KERNEL_BASE_SHA` |
| `make verify-integration` | Verify the integration commit; writes nothing |
| `make repro-integration` | Reproduce the integration commit in a scratch worktree |
| `make build` | Export `KERNEL_SHA` into `work/src` and build `Image` into `work/out` |
| `make gate` | Check the image against `configs/abi-baseline.json` |
| `make package` | Write the AnyKernel3 zip and checksums to `dist/` |

The outputs land in `dist/`:

- `dist/moonstone-susfs-<version>-ak3.zip`
- `dist/build-info.json`
- `dist/sha256sums.txt`

`build-info.json` names the integration commit (`kernel_sha`) and the merge commit it was created on (`kernel_base_sha`). The integration commit is tagged `moonstone-<kernel>-r<n>`; the tag is the pin, the branch is generated. [docs/PINS.md](docs/PINS.md) covers the pin model and the release steps that need a push.

Host packages, stage details, `JOBS` and ccache notes are in [docs/BUILD.md](docs/BUILD.md).
