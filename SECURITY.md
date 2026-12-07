# Security Policy

## Supported versions

No release is published yet. Once the first tagged release ships, only the latest tagged release and the current `master` branch receive security fixes. A build that did not pass `make gate` is not supported.

## Reporting a vulnerability

Report privately through the repository's Security tab using a private security advisory. Do not open a public issue for a vulnerability.

Include:

- affected file or workflow
- affected commit or release
- a minimal reproduction, without a real keybox or personal data
- impact, for example code execution on a build host, artifact tampering or a pin bypass
- whether the issue is already public

If the Security tab is unavailable, contact the maintainer through the profile listed on the repository. Do not send exploits to a public issue or a chat group.

## Scope

In scope:

- the build scripts in `scripts/`
- the workflows in `.github/workflows/`
- pin verification and the ABI gate
- package creation and checksum handling
- patch application and path handling
- dependency or action supply-chain issues in this repository

Out of scope:

- vulnerabilities in crDroid, BakaSU, SUSFS, AnyKernel3, the kernel or the ROM that are not caused by this repository
- Play Integrity or detector bypasses
- unlocking, rooting or warranty consequences
- third-party kernel managers, recoveries or modules
- physical access attacks

## Keyboxes and attestation

This repository does not distribute keyboxes, `keybox.xml`, attestation certificates or any material that impersonates a certified device. Do not attach such material to an issue, advisory or pull request.

A report that depends on a leaked keybox is out of scope. The project will not help obtain or redistribute one.

## Secrets and personal data

- Do not commit signing keys, tokens, passwords or device backups.
- Do not attach a boot image that contains personal data or a vendor ramdisk you do not have the right to redistribute.
- CI uses the default `GITHUB_TOKEN`; only the tag release job receives `contents: write`.

## Response

Reports are handled on a best-effort basis. The maintainer will confirm receipt, assess impact, prepare a fix and coordinate disclosure. There is no bug bounty.
