# Third-party components

This project builds on and redistributes work from other projects. Their licenses continue to apply to their files and binaries.

| Component | Pin | License | How it is used |
|---|---|---|---|
| crDroid Android SM6375 kernel | `42e99ef7fcd885b2e8c2ebbc7e0c700f1294c52d` | GPL-2.0 | Kernel source tree |
| Linux kernel | crDroid 14.0 head, 5.4.283 | GPL-2.0 | Kernel source and `Image` |
| BakaSU | `8b98ae9133db451b18069e162fd888742f7d2dd3` | GPL-3.0 | KernelSU fork and manager support |
| SUSFS | `76affd70abf61d77feb0a132f61365d6848505df` | GPL-3.0 | Kernel hiding patches and userspace tool |
| SUSFS 2.4.0 5.4 backport | `590a3c4b3e19b035f111bac492d22eddd46fbad8` | GPL-2.0 | SUSFS 2.4.0 kernel series and vendored sources for 5.4 |
| WireGuard | `18fbcd68a35a892527345dc5679d0b2d860ee004` | GPL-2.0 | In-tree WireGuard driver built into `Image` |
| AnyKernel3 | `41f04bdb4ee30a44e429c2c1131d5e8bb32b15f1` | BSD-3-Clause for the scripts; GPL-3.0+ for bundled `magiskboot` and `magiskpolicy` | On-device boot image patching |
| Android clang 6877366 | `730a4d0dc0bad4a69ce02382daecdebc126c0a7c`, clang 11.0.2 | Apache-2.0 with LLVM exception; bundled components under BSD-like and MIT terms | Kernel and host compiler |
| KernelSU | via BakaSU | GPL-2.0 for the kernel code | Upstream root manager foundation |

## Source and notices

- crDroid kernel: https://github.com/crdroidandroid/android_kernel_xiaomi_sm6375
- BakaSU: https://github.com/Baka-SU/BakaSU
- SUSFS: https://gitlab.com/simonpunk/susfs4ksu
- SUSFS 2.4.0 5.4 backport: https://github.com/limtis0/susfs-240-qgki54
- WireGuard: https://github.com/WireGuard/wireguard-linux-compat
- AnyKernel3: https://github.com/osm0sis/AnyKernel3
- Android clang prebuilt: https://github.com/prorooter007/android_prebuilts_clang_host_linux-x86_clang-6877366
- KernelSU: https://github.com/tiann/KernelSU

The clang prebuilt ships its own `NOTICE`, `MODULE_LICENSE_BSD_LIKE` and `MODULE_LICENSE_MIT` files under `work/toolchain/`. AnyKernel3 ships its license in `work/anykernel3/LICENSE`. Do not remove those files from a redistributed package.

## Distribution obligations

- The repository's own files are GPL-2.0; see `LICENSE`.
- BakaSU and SUSFS are GPL-3.0. If you distribute a kernel or manager build that contains their code, provide the corresponding source and keep their notices.
- The SUSFS 2.4.0 5.4 backport is GPL-2.0. Its patch series and vendored sources travel with the kernel source you publish.
- AnyKernel3 scripts are BSD-3-Clause; keep the copyright notice and disclaimer. The bundled `magiskboot` and `magiskpolicy` are GPL-3.0+.
- A published zip contains GPL-licensed kernel code. Publish the matching source pins from `pins.env` and `build-info.json` with it.
- Do not add proprietary vendor blobs, a keybox or a boot image you do not have the right to redistribute.

This file is a summary, not legal advice. Read the upstream license files before redistributing a package.
