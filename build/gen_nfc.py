#!/usr/bin/env python3
"""Build assets/unicode/nfc.bin from the Unicode data built into Python.

Format: "SFN1", u32 ccc entries, u32 decompositions, u32 compositions, then
  ccc:           {u32 code point, u32 combining class}        by code point
  decomposition: {u32 code point, u32 first, u32 second or 0} by code point
  composition:   {u32 first, u32 second, u32 composite}       by first, second
Hangul syllables are computed, not listed.
"""
import os
import struct
import sys
import unicodedata

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HANGUL = range(0xAC00, 0xD7A4)


def main():
    ccc, decompositions, compositions = [], [], []
    for cp in range(0x110000):
        if 0xD800 <= cp < 0xE000:
            continue
        char = chr(cp)
        if unicodedata.combining(char):
            ccc.append((cp, unicodedata.combining(char)))
        mapping = unicodedata.decomposition(char)
        if not mapping or mapping.startswith("<") or cp in HANGUL:
            continue
        parts = [int(p, 16) for p in mapping.split()]
        decompositions.append((cp, parts[0], parts[1] if len(parts) > 1 else 0))
        # composes back unless excluded
        if len(parts) == 2 and unicodedata.normalize("NFC", chr(parts[0]) + chr(parts[1])) == char:
            compositions.append((parts[0], parts[1], cp))
    compositions.sort()
    out = os.path.join(ROOT, "assets", "unicode", "nfc.bin")
    with open(out, "wb") as fh:
        fh.write(b"SFN1" + struct.pack("<III", len(ccc), len(decompositions), len(compositions)))
        for row in ccc + decompositions + compositions:
            fh.write(struct.pack(f"<{len(row)}I", *row))
    print(f"Unicode {unicodedata.unidata_version}: {len(ccc)} classes, {len(decompositions)} "
          f"decompositions, {len(compositions)} compositions, {os.path.getsize(out)} bytes", file=sys.stderr)


if __name__ == "__main__":
    main()
