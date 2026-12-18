#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Offline repository integrity checks used by CI."""

from __future__ import annotations

import json
import pathlib
import py_compile
import sys


ROOT = pathlib.Path(__file__).resolve().parents[1]
FORBIDDEN = {".apk", ".apks", ".aab", ".ko", ".so", ".elf", ".img", ".bin", ".log", ".jks", ".keystore", ".pem", ".key"}
SKIP_DIRS = {".git", ".venv", "__pycache__", "out", "build", "private"}


def fail(message: str) -> None:
    print(f"ERROR: {message}", file=sys.stderr)
    raise SystemExit(1)


def main() -> int:
    for path in ROOT.rglob("*"):
        if any(part in SKIP_DIRS for part in path.relative_to(ROOT).parts) or not path.is_file():
            continue
        if path.suffix.lower() in FORBIDDEN:
            fail(f"forbidden binary/private extension tracked: {path.relative_to(ROOT)}")

    for path in ROOT.rglob("*.json"):
        with path.open("r", encoding="utf-8") as stream:
            json.load(stream)

    profile_path = ROOT / "configs" / "CET-AL00-4.0.0.128-timer-profile.json"
    profile = json.loads(profile_path.read_text(encoding="utf-8"))
    if profile["release"] != "5.10.136-ga9c554378a4c-dirty":
        fail("profile release drifted")
    if profile["devices"] != {"HWCET": {"phys": {"load": "0xa8000000", "offset": None}}}:
        fail("profile device gate drifted")
    if profile["kernel"]["symbols"]["sig_enforce"] != "0x280e1c0":
        fail("sig_enforce drifted")

    target = (ROOT / "configs" / "timer-targets-cet.txt").read_text(encoding="utf-8").strip()
    if target != "ksu|com.resukisu.resukisu|/data/local/tmp/ghostlock-app/ksu-cet-handoff.sh|android12-5.10":
        fail("handoff target drifted")

    for path in (ROOT / "tools").glob("*.py"):
        py_compile.compile(str(path), doraise=True)

    print("repository validation passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
