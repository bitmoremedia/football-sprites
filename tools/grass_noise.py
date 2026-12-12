#!/usr/bin/env python3
"""The grass's noise, as a picture: playground/render/noise.png.

    tools/grass_noise.py            (writes it again: it is the same every time)

render/ground.fp makes the grass uneven with smooth noise: a number at every corner of a
grid, and smoothly from one to the next between them. It used to work the corners' numbers
out for every bit of grass in every frame; this is those same numbers for a grid 256 by
256, worked out once, which the shader looks up instead (the graphics chip does the
smoothing between them as it reads it). Red and green are the two numbers of the shader's
old hash2 at that corner, blue the one of its hash. It repeats every 256 squares of the
grid.
"""
import math
import os
import struct
import zlib

N = 256


def fract(x):
    return x - math.floor(x)


def hash1(x, y):
    q = [fract(x * 0.1031), fract(y * 0.1031), fract(x * 0.1031)]
    d = q[0] * (q[1] + 33.33) + q[1] * (q[2] + 33.33) + q[2] * (q[0] + 33.33)
    q = [v + d for v in q]
    return fract((q[0] + q[1]) * q[2])


def hash2(x, y):
    q = [fract(x * 0.1031), fract(y * 0.1030), fract(x * 0.0973)]
    d = q[0] * (q[1] + 33.33) + q[1] * (q[2] + 33.33) + q[2] * (q[0] + 33.33)
    q = [v + d for v in q]
    return fract((q[0] + q[1]) * q[2]), fract((q[0] + q[2]) * q[1])


def byte(v):
    return max(0, min(255, int(v * 255.0 + 0.5)))


def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)


def main():
    rows = bytearray()
    for y in range(N):
        rows.append(0)
        for x in range(N):
            a, b = hash2(x, y)
            rows += bytes((byte(a), byte(b), byte(hash1(x, y)), 255))
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", N, N, 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(bytes(rows), 9)) + chunk(b"IEND", b"")
    out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "playground", "render", "noise.png")
    with open(out, "wb") as f:
        f.write(png)
    print(os.path.normpath(out), len(png), "bytes")


if __name__ == "__main__":
    main()
