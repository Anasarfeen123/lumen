#!/usr/bin/env python3
"""screen-light.py <output> — how bright the picture on a screen is, 0–1 (services/SoftBright.qml).

Takes one tiny screenshot (grim, 5 %) into memory and averages it; nothing is saved."""
import subprocess, sys


def mean(ppm):
    """average light of a binary PPM (P6), 0–1"""
    f = ppm[:64].split(maxsplit=3)
    if len(f) < 4 or f[0] != b"P6":
        raise ValueError("not a PPM")
    w, h = int(f[1]), int(f[2])
    px = ppm[-w * h * 3:]
    n = len(px) // 3
    return (0.2126 * sum(px[0::3]) + 0.7152 * sum(px[1::3]) + 0.0722 * sum(px[2::3])) / (255 * n)


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else ""
    r = subprocess.run(["grim", "-s", "0.05", "-t", "ppm"] + (["-o", out] if out else []) + ["-"], capture_output=True)
    if r.returncode:
        sys.exit(1)
    print(round(mean(r.stdout), 3))
