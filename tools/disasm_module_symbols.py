#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Disassemble named symbols from an AArch64 relocatable kernel module."""

from __future__ import annotations

import argparse
from pathlib import Path

from capstone import CS_ARCH_ARM64, CS_MODE_LITTLE_ENDIAN, Cs
from elftools.elf.elffile import ELFFile
from elftools.elf.relocation import RelocationSection
from elftools.elf.sections import SymbolTableSection


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("module", type=Path)
    parser.add_argument("symbols", nargs="+")
    args = parser.parse_args()

    with args.module.open("rb") as stream:
        elf = ELFFile(stream)
        symtab = next(
            section
            for section in elf.iter_sections()
            if isinstance(section, SymbolTableSection) and section.name == ".symtab"
        )

        labels: dict[int, dict[int, list[str]]] = {}
        matches = []
        for index, symbol in enumerate(symtab.iter_symbols()):
            shndx = symbol["st_shndx"]
            if isinstance(shndx, int):
                labels.setdefault(shndx, {}).setdefault(int(symbol["st_value"]), []).append(symbol.name)
            if symbol.name in args.symbols:
                matches.append((index, symbol))

        relocations: dict[int, dict[int, list[str]]] = {}
        for section in elf.iter_sections():
            if not isinstance(section, RelocationSection):
                continue
            target = int(section["sh_info"])
            for relocation in section.iter_relocations():
                symbol = symtab.get_symbol(int(relocation["r_info_sym"]))
                addend = int(relocation.entry.get("r_addend", 0))
                note = f"{section.name}: {symbol.name}"
                if addend:
                    note += f" {addend:+#x}"
                note += f" (type {int(relocation['r_info_type'])})"
                relocations.setdefault(target, {}).setdefault(int(relocation["r_offset"]), []).append(note)

        md = Cs(CS_ARCH_ARM64, CS_MODE_LITTLE_ENDIAN)
        for _index, symbol in matches:
            shndx = symbol["st_shndx"]
            if not isinstance(shndx, int):
                print(f"\n{symbol.name}: non-section symbol ({shndx})")
                continue
            section = elf.get_section(shndx)
            start, size = int(symbol["st_value"]), int(symbol["st_size"])
            blob = section.data()[start : start + size]
            print(f"\n{symbol.name}: {section.name}+0x{start:x}, size=0x{size:x}")
            for instruction in md.disasm(blob, start):
                names = [name for name in labels.get(shndx, {}).get(instruction.address, []) if name]
                if names:
                    print("  <" + " / ".join(names) + ">")
                notes = []
                for offset in range(instruction.address, instruction.address + instruction.size):
                    notes.extend(relocations.get(shndx, {}).get(offset, []))
                suffix = "  ; " + " | ".join(notes) if notes else ""
                print(
                    f"  {instruction.address:08x}: {instruction.bytes.hex(' '):11s}  "
                    f"{instruction.mnemonic:9s} {instruction.op_str}{suffix}"
                )

        missing = set(args.symbols) - {symbol.name for _index, symbol in matches}
        if missing:
            print("\nMissing: " + ", ".join(sorted(missing)))
            return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
