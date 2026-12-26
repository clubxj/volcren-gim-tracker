#!/usr/bin/env python3
"""Draws plugin/icon.png, three iron helmets, at the 30x30 the client shows."""

import struct
import zlib
from pathlib import Path

SIDE = 30
OUTLINE = (0, 0, 1, 255)
CLEAR = (0, 0, 0, 0)
HELMET = [
    "...LLMMM...",
    "..LLMMMMD..",
    ".LLMMMMMDD.",
    ".LMMMMMMDD.",
    "LLMMMMMMMDD",
    "LMMMMMMMMDD",
    "LKKKKMKKKKD",
    "LKKKKMKKKKD",
    "LMMMKMKMMDD",
    "LMMMKMKMMDD",
    "LMMMKMKMMDD",
    ".LMMKMKMDD.",
    ".LMMKMKMDD.",
    "..LMMMMDD..",
]
FRONT = {"L": (214, 220, 226, 255), "M": (158, 166, 174, 255), "D": (98, 106, 114, 255), "K": (24, 26, 30, 255)}
BACK = {"L": (142, 150, 158, 255), "M": (104, 112, 120, 255), "D": (66, 72, 80, 255), "K": (18, 20, 24, 255)}


def draw(pixels, colors, left, top):
    shape = {
        (left + x, top + y): colors[letter]
        for y, row in enumerate(HELMET)
        for x, letter in enumerate(row)
        if letter != "."
    }
    for x, y in shape:
        for near in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if near not in shape:
                pixels[near] = OUTLINE
    pixels.update(shape)


def png(pixels):
    rows = b"".join(
        b"\0" + b"".join(bytes(pixels.get((x, y), CLEAR)) for x in range(SIDE)) for y in range(SIDE)
    )

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    header = struct.pack(">IIBBBBB", SIDE, SIDE, 8, 6, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b"")


def main():
    pixels = {}
    draw(pixels, BACK, 2, 4)
    draw(pixels, BACK, 17, 4)
    draw(pixels, FRONT, 9, 11)
    (Path(__file__).resolve().parent.parent / "plugin" / "icon.png").write_bytes(png(pixels))


if __name__ == "__main__":
    main()
