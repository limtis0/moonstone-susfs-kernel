# 0003: Hard ABI gate

- Status: Accepted
- Date: 2026-12-05
- Amended: 2026-12-07 to describe the shipped kernel pair
- Amended: 2026-12-08 to read vermagic from the image and run the gate from `make all`

## Context

The vendor modules are built against the stock 5.4.259 QGKI kernel with full LTO, CFI and modversions. A rebuilt kernel can boot and still fail to load Wi-Fi, audio, camera or touch modules when the release string, modversions or CFI layout changes. A soft warning would let a broken image reach a release.

## Decision

`make gate` is mandatory and fails closed. `make all` runs it before `package`. It compares the pinned kernel SHA, the required config values, `make kernelrelease`, `linux_banner` and the image `vermagic` with `configs/abi-baseline.json`. `make all` produces no package from an image that fails it.

## Consequences

- The baseline describes the shipped kernel, not the stock one, because the stock source commit was never published.
- Vendor module CRCs stay a report; no vendor module is used.
- A gate failure is treated as a source or configuration defect, not as a reason to relax the baseline.
- Builds are slower because the gate needs a real `Image` and `.config`; `vermagic` is read from the image, so no module is required.
- A green gate is evidence of ABI compatibility, not of device stability; boot testing is still required.
