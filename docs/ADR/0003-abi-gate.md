# 0003: Hard ABI gate

- Status: Accepted
- Date: 2026-12-05

## Context

The vendor modules are built against the stock 5.4.259 QGKI kernel with full LTO, CFI and modversions. A rebuilt kernel can boot and still fail to load Wi-Fi, audio, camera or touch modules when the release string, modversions or CFI layout changes. A soft warning would let a broken image reach a release.

## Decision

`make gate` is mandatory and fails closed. It compares the pinned kernel SHA, the required config values, `make kernelrelease`, `linux_banner` and module `vermagic` with `configs/abi-baseline.json`. No release is produced from an image that fails it.

## Consequences

- The current branch cannot release: it reports 5.4.283 while the stock kernel is 5.4.259.
- The exact 5.4.259 source commit must be pinned before a release tag is cut.
- A gate failure is treated as a source or configuration defect, not as a reason to relax the baseline.
- Builds are slower because the gate needs a real `Image`, `.config` and at least one module.
- A green gate is evidence of ABI compatibility, not of device stability; boot testing is still required.
