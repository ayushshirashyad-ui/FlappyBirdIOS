#!/usr/bin/env python3
import struct
import zlib
from pathlib import Path

SIZE = 1024


def pixel(x: int, y: int) -> tuple[int, int, int, int]:
    cx, cy = SIZE / 2, SIZE / 2 + 20
    dx, dy = x - cx, y - cy
    dist = (dx * dx + dy * dy) ** 0.5

    sky = (88, 188, 230, 255)
    if dist < 250:
        # yellow bird body
        r, g, b = 255, 214, 46
        if dx > 40 and abs(dy) < 40 and dist < 230:
            r, g, b = 245, 130, 40  # beak
        if dx > 20 and dy < -40 and (dx - 50) ** 2 + (dy + 70) ** 2 < 35**2:
            r, g, b = 255, 255, 255  # eye white
        if dx > 28 and dy < -48 and (dx - 58) ** 2 + (dy + 78) ** 2 < 14**2:
            r, g, b = 30, 30, 30  # pupil
        if dx < -40 and abs(dy - 20) < 50 and dist < 210:
            r, g, b = 250, 158, 40  # wing
        return r, g, b, 255
    if dist < 262:
        return 180, 120, 20, 255
    return sky


def write_png(path: Path) -> None:
    raw = bytearray()
    for y in range(SIZE):
        raw.append(0)
        for x in range(SIZE):
            raw.extend(pixel(x, y))

    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", SIZE, SIZE, 8, 6, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    path.write_bytes(png)


if __name__ == "__main__":
    out = Path(__file__).resolve().parents[1] / "FlappyBird/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
    write_png(out)
    print(out)
