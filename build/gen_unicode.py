#!/usr/bin/env python3
"""Build assets/unicode/grapheme.bin from the Unicode Character Database.

Download into build/ucd/ from https://www.unicode.org/Public/16.0.0/ucd/ :
auxiliary/GraphemeBreakProperty.txt, emoji/emoji-data.txt,
DerivedCoreProperties.txt

Format: "SFU1", u32 block count, u16 stage1[0x1100], then 256-byte blocks.
Property byte: bits 0-3 break class, bit 4 Extended_Pictographic,
bits 5-6 Indic_Conjunct_Break (1 consonant, 2 linker, 3 extend).
"""
import os
import struct

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CLASSES = ["Other", "CR", "LF", "Control", "Extend", "ZWJ", "Regional_Indicator",
           "Prepend", "SpacingMark", "L", "V", "T", "LV", "LVT"]
INCB = {"Consonant": 1, "Linker": 2, "Extend": 3}


def entries(name):
    with open(os.path.join(ROOT, "build", "ucd", name), encoding="utf-8") as fh:
        for line in fh:
            fields = [f.strip() for f in line.split("#")[0].split(";")]
            if len(fields) < 2:
                continue
            first, _, last = fields[0].partition("..")
            yield range(int(first, 16), int(last or first, 16) + 1), fields[1:]


def main():
    props = bytearray(0x110000)
    for cps, fields in entries("GraphemeBreakProperty.txt"):
        for cp in cps:
            props[cp] |= CLASSES.index(fields[0])
    for cps, fields in entries("emoji-data.txt"):
        if fields[0] == "Extended_Pictographic":
            for cp in cps:
                props[cp] |= 0x10
    for cps, fields in entries("DerivedCoreProperties.txt"):
        if fields[0] == "InCB":
            for cp in cps:
                props[cp] |= INCB[fields[1]] << 5

    blocks, index, stage1 = [], {}, []
    for start in range(0, 0x110000, 256):
        block = bytes(props[start:start + 256])
        if block not in index:
            index[block] = len(blocks)
            blocks.append(block)
        stage1.append(index[block])
    out = os.path.join(ROOT, "assets", "unicode", "grapheme.bin")
    with open(out, "wb") as fh:
        fh.write(b"SFU1" + struct.pack("<I", len(blocks)))
        fh.write(struct.pack(f"<{len(stage1)}H", *stage1))
        fh.write(b"".join(blocks))
    print(out, os.path.getsize(out), "bytes")


if __name__ == "__main__":
    main()
