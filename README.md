# moonstone-susfs-kernel

A reproducible BakaSU with SUSFS kernel build for the POCO X5 5G and Redmi Note 12 5G (`moonstone` / `stone`), Qualcomm SM6375, Linux 5.4 QGKI, crDroid 10.11 Android 14. Every external source is pinned by commit SHA in `pins.env`, and the result is an AnyKernel3 zip that replaces only the kernel and keeps the installed ramdisk. The fork ships this image as the boot kernel of `limtis0/moonstone-crdroid`; the stock `5.4.259` image stays available for rollback. See [docs/ABI.md](docs/ABI.md).

## Build

```
git clone https://github.com/limtis0/moonstone-susfs-kernel.git
cd moonstone-susfs-kernel
make
```

`make` runs `verify-pins`, `fetch`, `verify-checkouts`, `integrate`, `build`, `gate` and `package`. `make gate` also runs alone after a build.

The outputs land in `dist/`:

- `dist/moonstone-susfs-<version>-ak3.zip`
- `dist/build-info.json`
- `dist/sha256sums.txt`

Host packages, stage details, `JOBS` and ccache notes are in [docs/BUILD.md](docs/BUILD.md).
