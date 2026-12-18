#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Adapt DCO's hard-coded KernelSU commit_creds resolver to CET-AL00.

The donor shim derives the KASLR slide from __arm64_sys_ni_syscall and then
adds a hard-coded commit_creds link address. Both addresses differ on CET.
This patch changes only three move-wide instructions and refuses unknown input.
"""

from __future__ import annotations

import argparse
import hashlib
import struct
from pathlib import Path

from elftools.elf.elffile import ELFFile
from elftools.elf.sections import SymbolTableSection


DCO_INPUT_SHA256 = "253d6cfb5085a25ca65270c4916b8a645da36d6ea6426599bad82b8b3c052419"
CET_OUTPUT_SHA256 = "9e8b67368ab04f5e3e9a735327fa3ae6c9ac02fef079b2c0a2281fdc82738d68"
DCO_ANCHOR = 0xFFFFFFC0100B1EAC
CET_ANCHOR = 0xFFFFFFC0100B1EC8
DCO_COMMIT_CREDS = 0xFFFFFFC01017F448
CET_COMMIT_CREDS = 0xFFFFFFC01017F290


def movn_low16_x(register: int, value: int) -> int:
    imm16 = (~value) & 0xFFFF
    return 0x92800000 | (imm16 << 5) | register


def movz_x(register: int, value: int) -> int:
    if value & ~0xFFFF:
        raise ValueError(f"{value:#x} cannot be encoded by one MOVZ")
    return 0xD2800000 | (value << 5) | register


def sha256(data: bytes | bytearray) -> str:
    return hashlib.sha256(data).hexdigest()


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("input", type=Path, help="DCO assets/kernelsu_shim_v3.ko")
    parser.add_argument("output", type=Path, help="patched output path")
    args = parser.parse_args()

    original = args.input.read_bytes()
    if sha256(original) != DCO_INPUT_SHA256:
        raise SystemExit("refusing input with an unknown SHA-256")
    data = bytearray(original)

    with args.input.open("rb") as stream:
        elf = ELFFile(stream)
        text = elf.get_section_by_name(".text")
        symtab = next(
            section
            for section in elf.iter_sections()
            if isinstance(section, SymbolTableSection) and section.name == ".symtab"
        )
        commit_symbols = [
            symbol
            for symbol in symtab.iter_symbols()
            if symbol.name == "commit_creds"
            and symbol["st_shndx"] == elf.get_section_index(".text")
        ]
        if len(commit_symbols) != 1:
            raise SystemExit(f"expected one commit_creds wrapper, found {len(commit_symbols)}")
        wrapper = commit_symbols[0]
        if int(wrapper["st_value"]) != 0x9FB0 or int(wrapper["st_size"]) != 0xE8:
            raise SystemExit("unexpected commit_creds wrapper layout")
        text_file_offset = int(text["sh_offset"])

    patches = [
        (0x9FFC, movn_low16_x(8, DCO_ANCHOR), movn_low16_x(8, CET_ANCHOR), "anchor compare"),
        (0xA044, movz_x(8, (-DCO_ANCHOR) & 0xFFFF), movz_x(8, (-CET_ANCHOR) & 0xFFFF), "anchor subtraction"),
        (0xA05C, movn_low16_x(8, DCO_COMMIT_CREDS), movn_low16_x(8, CET_COMMIT_CREDS), "commit_creds target"),
    ]

    expected_bytes = set()
    for section_offset, expected, replacement, description in patches:
        file_offset = text_file_offset + section_offset
        actual = struct.unpack_from("<I", data, file_offset)[0]
        if actual != expected:
            raise SystemExit(
                f"{description}: expected {expected:#010x} at {file_offset:#x}, "
                f"found {actual:#010x}"
            )
        struct.pack_into("<I", data, file_offset, replacement)
        expected_bytes.update(range(file_offset, file_offset + 4))
        print(f"{description}: .text+0x{section_offset:x} {expected:#010x} -> {replacement:#010x}")

    if len(data) != len(original):
        raise SystemExit("module size changed unexpectedly")
    changed = {index for index, (old, new) in enumerate(zip(original, data)) if old != new}
    if not changed.issubset(expected_bytes):
        raise SystemExit("bytes outside the three expected instructions changed")
    if sha256(data) != CET_OUTPUT_SHA256:
        raise SystemExit(f"unexpected output SHA-256: {sha256(data)}")

    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_bytes(data)
    print(f"changed bytes : {len(changed)} within three instructions")
    print(f"module size   : {len(data)} bytes (unchanged)")
    print(f"input sha256  : {sha256(original)}")
    print(f"output sha256 : {sha256(data)}")


if __name__ == "__main__":
    main()
