# Contributing

Contributions are welcome when they keep the project auditable and fail closed.

- Do not commit APK, KO, SO, ELF, firmware, `vmlinux`, logs, dumps, signing material, or user data.
- New device ports need exact product/build/release gates, upstream commit locks, profile derivation notes, input/output hashes, and sanitized device evidence.
- Never weaken a hash/layout/device check to make an unknown input “work.” Add a separately reviewed variant instead.
- Source files should carry an SPDX identifier. Original contributions are accepted under GPL-2.0-only unless clearly placed in a separately licensed directory.
- Keep “actually device-tested,” “derived but untested,” and “research reference” claims distinct.
- Run `python tools/validate_repo.py` before opening a pull request.

Issues must follow the privacy guidance in [SECURITY.md](SECURITY.md).
