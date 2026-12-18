# Security policy

This repository intentionally contains a working exact-build kernel exploitation and root handoff recipe. Use it only on devices you own or are explicitly authorized to test.

## Reporting a problem

For a safety bug in the repository (wrong device gate, unintended persistent modification, leaked secret, or a condition that can corrupt data), open a minimal issue without private device data. For a not-yet-public vulnerability, use the repository owner's GitHub private vulnerability reporting channel instead of a public issue.

Never attach:

- device serial, IMEI, phone number, account identifiers, or personal App data;
- full logcat, `/proc/kallsyms`, pstore, recovery logs, or firmware decryption material;
- proprietary firmware/APK/KO/`ksud` binaries;
- keystores, passwords, tokens, cookies, or ADB private keys.

Provide only the exact public build string, kernel release, script version, failing stage, relevant hashes, and the smallest sanitized excerpt.

## Supported target

Only `HWCET`, build `4.0.0.128(C00E116R5P6)`, kernel `5.10.136-ga9c554378a4c-dirty` has device evidence. Other targets are unsupported until independently derived and reviewed.
