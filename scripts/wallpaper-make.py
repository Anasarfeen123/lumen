#!/usr/bin/env python3
"""wallpaper-make.py: Lumen's own wallpapers, drawn here at your screen's size.

  wallpaper-make.py all [--size WxH]        the collection → ~/.local/share/lumen/wallpapers
                                            (only what's missing; prints each file as it's done)
  wallpaper-make.py one <name> <file> [--size WxH]
  wallpaper-make.py names
  wallpaper-make.py live                    (for Lumen's developers) the shaders of the moving ones, needs qsb
The same name always gives the same picture. Needs python3-numpy and python3-pillow. Nothing is downloaded.
"""
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

TAU = 6.283185307179586

# dark → light, a few stops each
INK = {
    "ember": ["#12060c", "#3d0f22", "#8c2436", "#e0603f", "#ffc27a"],
    "ion": ["#030b16", "#07283f", "#0b5a7a", "#2fb3cf", "#c5f4f2"],
    "iris": ["#0a0718", "#231650", "#56379e", "#a37be6", "#f3d3f5"],
    "jade": ["#04100d", "#0b2f28", "#17695a", "#5cb996", "#e6f3c4"],
    "rose": ["#180a14", "#4b1a3a", "#a5446a", "#f08f94", "#ffe0c4"],
    "dusk": ["#0b1026", "#2a2a5c", "#7a4a85", "#e08478", "#ffd9a0"],
    "slate": ["#0a0c10", "#1b2129", "#3a4653", "#7c8c9b", "#dfe6ea"],
    "dawn": ["#2d3f5e", "#6d7fa3", "#c79fb0", "#f5c4a8", "#fff0d8"],
    "orchid": ["#14061a", "#3d1450", "#85318c", "#d870bd", "#ffd6ea"],
    "ocean": ["#040a1c", "#0c2350", "#1f4f9c", "#5a9be0", "#d6ecff"],
    "sand": ["#17100a", "#43301f", "#8c6844", "#d2a878", "#fbecd0"],
    "forest": ["#070d08", "#1a2c1c", "#41603a", "#8fae6c", "#edf0c8"],
}

# name: (how, colours, seed)
STILLS = {
    "Ember silk": ("silk", "ember", 3), "Ion silk": ("silk", "ion", 11), "Iris silk": ("silk", "iris", 24), "Slate silk": ("silk", "slate", 8),
    "Dusk ridges": ("ridges", "dusk", 5), "Dawn ridges": ("ridges", "dawn", 14), "Jade ridges": ("ridges", "jade", 21), "Ember ridges": ("ridges", "ember", 2),
    "Rose glow": ("glow", "rose", 4), "Ion glow": ("glow", "ion", 9), "Dusk glow": ("glow", "dusk", 17),
    "Night sky": ("night", "ion", 6), "Violet night": ("night", "iris", 12),
    "Slate contours": ("contours", "slate", 7), "Jade contours": ("contours", "jade", 19),
    "Rose silk": ("silk", "rose", 31), "Jade silk": ("silk", "jade", 37), "Ocean silk": ("silk", "ocean", 42), "Orchid silk": ("silk", "orchid", 46), "Sand silk": ("silk", "sand", 53),
    "Rose ridges": ("ridges", "rose", 33), "Ocean ridges": ("ridges", "ocean", 38), "Slate ridges": ("ridges", "slate", 44), "Forest ridges": ("ridges", "forest", 49), "Orchid ridges": ("ridges", "orchid", 57), "Sand ridges": ("ridges", "sand", 61),
    "Ember glow": ("glow", "ember", 34), "Iris glow": ("glow", "iris", 39), "Jade glow": ("glow", "jade", 43), "Dawn glow": ("glow", "dawn", 48), "Ocean glow": ("glow", "ocean", 55),
    "Ocean night": ("night", "ocean", 35), "Rose night": ("night", "rose", 41), "Jade night": ("night", "jade", 47), "Dusk night": ("night", "dusk", 58),
    "Ion contours": ("contours", "ion", 36), "Ember contours": ("contours", "ember", 40), "Iris contours": ("contours", "iris", 45), "Sand contours": ("contours", "sand", 51), "Ocean contours": ("contours", "ocean", 59),
}
# the same pictures, moving: drawn live by the graphics chip (shell/modules/background/live)
LIVE = ["Ember silk", "Ion silk", "Iris silk", "Slate silk", "Rose silk", "Jade silk", "Ocean silk", "Orchid silk", "Sand silk",
        "Rose glow", "Ion glow", "Dusk glow", "Ember glow", "Iris glow", "Jade glow", "Dawn glow", "Ocean glow"]


def drawing(w, h):
    import numpy as np
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    x, y = x / h, y / h                                     # the height is 1, whatever the shape
    wide = w / h

    fine = 8192
    ramp = {}
    for ink, colours in INK.items():
        stops = np.array([[int(c[i:i + 2], 16) for i in (1, 3, 5)] for c in colours]) / 255
        ramp[ink] = np.stack([np.interp(np.linspace(0, 1, fine), np.linspace(0, 1, len(stops)), stops[:, c]) for c in range(3)], -1).astype(np.float32)

    def paint(ink, v):
        return ramp[ink][(np.clip(v, 0, 1) * (fine - 1) + 0.5).astype(np.int32)]

    def sway(t, own):
        """A little to and fro around the still picture, each part in its own time; t = 0 is the still itself."""
        return 0.07 * float(np.sin(TAU * (t + own)) - np.sin(TAU * own))

    def waves(rng, px, py, n, low, high, t=0.0):
        """A smooth field out of a few long waves, about −1 … 1. t goes round once, 0 … 1."""
        out = 0
        for _ in range(n):
            a, f, p, k = float(rng.uniform(0, TAU)), float(rng.uniform(low, high)), float(rng.uniform(0, TAU)), int(rng.choice([-1, 1]))
            out = out + np.sin(px * float(np.cos(a) * f * TAU) + py * float(np.sin(a) * f * TAU) + (p + k * TAU * sway(t, p / TAU)))
        return out / n ** 0.5

    def smooth(a, b, v):
        v = np.clip((v - a) / (b - a), 0, 1)
        return v * v * (3 - 2 * v)

    def silk(ink, seed, t):
        """Sheets of cloth lying over each other: each lit along its edge, falling into shade behind the next."""
        rng = np.random.default_rng(seed)
        lean = float(rng.uniform(0.35, 0.6) * rng.choice([-1, 1]))
        along, across = x + y * lean, y - (x - wide / 2) * lean
        out = paint(ink, 0.10 + 0.22 * (1 - y))
        sheets = 9
        for i in range(sheets):
            near = i / (sheets - 1)
            top = -0.42 + 1.55 * near ** 0.92
            for k, amp in ((0.35, 0.17), (0.75, 0.075), (1.3, 0.026)):
                long, at, way = float(rng.uniform(0.8, 1.2)), float(rng.uniform(0, 1)), int(rng.choice([-1, 1]))
                top = top + amp * np.sin(TAU * (along * (k * long) + (at + way * sway(t, near + k))))
            depth = across - top
            inside = smooth(-0.0011, 0.0011, depth)[..., None]
            shadow = np.exp(-np.clip(-depth, 0, None) * 11) * 0.5                   # what this sheet throws on the ones behind
            out = out * (1 - shadow[..., None] * (1 - inside))
            tone = 0.16 + 0.5 * (0.5 + 0.5 * float(np.sin(near * 5.3 + seed)))
            fall = np.exp(-np.clip(depth, 0, None) * float(rng.uniform(3.2, 5.5)))
            swell = 0.09 * np.sin(TAU * (along * 0.5 + across * 0.35 + i * 0.37 + sway(t, near)))
            sheet = paint(ink, tone * (0.3 + 0.75 * fall) + swell * fall)
            sheet = sheet + (np.exp(-np.clip(depth, 0, None) * 160) * 0.10 * (0.6 + swell * 4))[..., None]      # the hem catches the light
            out = out * (1 - inside) + sheet * inside
        return out

    def glow(ink, seed, t):
        """Lights of a few colours melting into each other."""
        rng = np.random.default_rng(seed)
        bend = waves(rng, x, y, 3, 0.35, 0.8, t) * 0.13
        px, py = x + bend, y + waves(rng, x, y, 3, 0.35, 0.8, t) * 0.13
        total, out = 0.0, 0.0
        tones = [0.02, 0.98, 0.3, 0.62, 0.12, 0.8, 0.45]
        for i, tone in enumerate(tones):
            a, r = rng.uniform(0, 1), 0.07
            cx = float((i + 0.5) / len(tones) * wide * 1.1 - 0.05 * wide + r * np.cos(TAU * (a + sway(t, a) * 2)))
            cy = float(rng.uniform(0.0, 0.42) + (0.55 if i % 2 else 0) + r * np.sin(TAU * (a + sway(t, a) * 2)))
            weight = np.exp(-(((px - cx) / 0.36) ** 2 + ((py - cy) / 0.36) ** 2)) + 1e-4
            out = out + paint(ink, np.float32(tone)) * weight[..., None]
            total = total + weight
        return out / total[..., None]

    def line(rng, rough):
        """The outline of a mountain range along x."""
        out, amp, f = 0, 1.0, rng.uniform(0.5, 0.9)
        for _ in range(9):
            s = x[0] * f + rng.uniform(0, 9)
            out = out + amp * (1 - 2 * np.abs((s % 1) - 0.5) * 2 if rough and f > 1.2 else np.sin(s * TAU))
            amp, f = amp * 0.47, f * 2.03
        return out

    def ridges(ink, seed, t):
        rng = np.random.default_rng(seed)
        sky = 1 - smooth(-0.05, 0.75, y) * 0.0
        out = paint(ink, 0.45 + 0.5 * smooth(0, 0.62, y) * sky)
        sx, sy = wide * rng.uniform(0.3, 0.7), rng.uniform(0.3, 0.4)
        d = np.sqrt((x - sx) ** 2 + (y - sy) ** 2)
        out += (np.exp(-d * 5) * 0.28)[..., None]
        out = out + (1 - out) * (1 - smooth(0.055, 0.0575, d))[..., None] * 0.85
        layers = 6
        for i in range(layers):
            near = i / (layers - 1)
            top = 0.47 + 0.4 * near ** 1.15 - line(rng, True) * (0.028 + 0.036 * near)
            depth = y - top[None, :]
            inside = smooth(-0.0009, 0.0009, depth)[..., None]
            mist = np.exp(-np.clip(depth, 0, None) * (5 - 2 * near))
            shade = paint(ink, (0.62 - 0.62 * near) + 0.13 * (1 - near) * (1 - mist) + 0.02)
            out = out * (1 - inside) + shade * inside
        return out

    def night(ink, seed, t):
        rng = np.random.default_rng(seed)
        out = paint(ink, 0.04 + 0.3 * smooth(0.1, 1.05, y))
        def cloudy(px, py):                                     # finer and finer: dust, not blobs
            v, amp, f = 0, 1.0, 1.1
            for _ in range(6):
                v = v + amp * waves(rng, px, py, 9, f * 0.6, f * 1.5)
                amp, f = amp * 0.62, f * 2.1
            return v / 2.1
        a = cloudy(x, y)
        band = np.exp(-((y - 0.86 + x * 0.42 + a * 0.05) / 0.2) ** 2)
        cloud = cloudy(x + a * 0.04, y)
        lane = smooth(0.1, 0.9, np.exp(-((y - 0.88 + x * 0.42 + cloud * 0.07) / 0.045) ** 2) * (0.6 + 0.4 * a))         # the dark lane down the middle
        milk = band * np.clip(0.55 + 0.45 * cloud, 0, 1.5) * (1 - 0.75 * lane)
        out += paint(ink, 0.48 + 0.24 * cloud) * (milk * 0.36)[..., None]
        for n, size, power in ((int(2600 * wide), 0.0006, 0.5), (int(170 * wide), 0.0010, 0.9), (int(14 * wide), 0.0017, 1.0)):
            for px, py, br, ph, tw in zip(rng.uniform(0, wide, n), rng.uniform(0, 0.93, n), rng.uniform(0.25, 1, n), rng.uniform(0, 1, n), rng.integers(1, 5, n)):
                r = max(2, int(size * h * 4)); cx, cy = int(px * h), int(py * h)
                y0, y1, x0, x1 = max(0, cy - r), min(h, cy + r + 1), max(0, cx - r), min(w, cx + r + 1)
                if y0 >= y1 or x0 >= x1:
                    continue
                spot = np.exp(-((x[y0:y1, x0:x1] - px) ** 2 + (y[y0:y1, x0:x1] - py) ** 2) / max(size, 0.7 / h) ** 2)
                out[y0:y1, x0:x1] += (spot * br * power * (0.72 + 0.28 * np.sin(TAU * (ph + tw * t))))[..., None]
        for near in (0, 1):
            top = 0.86 + 0.07 * near - line(rng, True) * 0.03
            inside = smooth(-0.0009, 0.0009, y - top[None, :])[..., None]
            out = out * (1 - inside) + paint(ink, np.full_like(y, 0.11 - 0.1 * near)) * inside
        return out

    def contours(ink, seed, t):
        rng = np.random.default_rng(seed)
        a = waves(rng, x, y, 4, 0.4, 0.9) * 0.15
        v = waves(rng, x + a, y - a, 5, 0.3, 0.95)
        gy, gx = np.gradient(v, 1 / h)
        far = np.abs(((v * 7) % 1) - 0.5) / (np.sqrt(gx * gx + gy * gy) * 7 + 0.15)        # distance to the nearest line
        lines = 1 - smooth(0.0007, 0.0021, far)
        return paint(ink, 0.1 + 0.1 * (0.5 + 0.35 * v)) + paint(ink, 0.55 + 0.2 * v) * (lines * 0.42)[..., None]

    kinds = dict(silk=silk, glow=glow, ridges=ridges, night=night, contours=contours)
    noise = np.random.default_rng(1).normal(0, 0.006, (h, w, 1)).astype(np.float32)         # keeps soft gradients from banding; it must not move

    def draw(spec, t=0.0):
        how, ink, seed = spec
        out = kinds[how](ink, seed, t)
        out = out * (1 - 0.16 * smooth(0.55, 1.3, np.hypot((x - wide / 2) / wide * 1.7, (y - 0.5) * 1.3)))[..., None]
        return (np.clip(out + noise, 0, 1) * 255 + 0.5).astype(np.uint8)
    return draw


def still(spec, path, w, h):
    from PIL import Image
    big = Image.fromarray(drawing(w, h)(spec))
    part = path.with_name("." + path.name + ".part")
    big.save(part, "JPEG", quality=93, subsampling=0)
    part.replace(path)


def live(spec):
    """The shader (GLSL for Qt) that moves a silk or a glow. Its numbers come from the same seed, so it starts as the still picture."""
    import numpy as np
    how, ink, seed = spec
    rng = np.random.default_rng(seed)
    n = lambda v: f"{float(v):.6f}"
    stops = [", ".join(n(int(c[i:i + 2], 16) / 255) for i in (1, 3, 5)) for c in INK[ink]]
    body = []
    if how == "silk":
        lean = rng.uniform(0.35, 0.6) * rng.choice([-1, 1])
        body += [f"float along = x + y * {n(lean)}, across = y - (x - wide / 2.0) * {n(lean)};", "vec3 c = paint(0.10 + 0.22 * (1.0 - y));"]
        for i in range(9):
            near = i / 8
            top = n(-0.42 + 1.55 * near ** 0.92)
            for k, amp in ((0.35, 0.17), (0.75, 0.075), (1.3, 0.026)):
                long, at, way = rng.uniform(0.8, 1.2), rng.uniform(0, 1), rng.choice([-1, 1])
                top += f" + {n(amp)} * sin(TAU * (along * {n(k * long)} + {n(at)} + {n(way)} * sway({n(near + k)})))"
            tone, fall = 0.16 + 0.5 * (0.5 + 0.5 * np.sin(near * 5.3 + seed)), rng.uniform(3.2, 5.5)
            body.append(f"c = sheet(c, across - ({top}), {n(tone)}, {n(fall)}, 0.09 * sin(TAU * (along * 0.5 + across * 0.35 + {n(i * 0.37)} + sway({n(near)}))));")
    else:
        def waves():
            parts = []
            for _ in range(3):
                a, f, p, k = rng.uniform(0, TAU), rng.uniform(0.35, 0.8), rng.uniform(0, TAU), rng.choice([-1, 1])
                parts.append(f"sin(x * {n(np.cos(a) * f * TAU)} + y * {n(np.sin(a) * f * TAU)} + {n(p)} + {n(k)} * TAU * sway({n(p / TAU)}))")
            return f"({' + '.join(parts)}) * {n(0.13 / 3 ** 0.5)}"
        body += [f"float px = x + {waves()};", f"float py = y + {waves()};", "vec3 c = vec3(0.0); float total = 0.0;"]
        tones = [0.02, 0.98, 0.3, 0.62, 0.12, 0.8, 0.45]
        for i, tone in enumerate(tones):
            a = rng.uniform(0, 1)
            cy = rng.uniform(0.0, 0.42) + (0.55 if i % 2 else 0)
            body.append(f"light(c, total, px - ({n((i + 0.5) / len(tones) * 1.1 - 0.05)} * wide + 0.07 * cos(TAU * ({n(a)} + sway({n(a)}) * 2.0))), "
                        f"py - ({n(cy)} + 0.07 * sin(TAU * ({n(a)} + sway({n(a)}) * 2.0))), {n(tone)});")
        body.append("c /= total;")
    lines = "\n    ".join(body)
    return f"""#version 440
// Written by scripts/wallpaper-make.py live. Don't edit.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {{ mat4 qt_Matrix; float qt_Opacity; float turn; float wide; float high; }};
const float TAU = 6.283185;
const vec3 INK[5] = vec3[5]({", ".join(f"vec3({s})" for s in stops)});
vec3 paint(float v) {{ v = clamp(v, 0.0, 1.0) * 4.0; int i = int(min(v, 3.0)); return mix(INK[i], INK[i + 1], v - float(i)); }}
float sway(float own) {{ return 0.07 * (sin(TAU * (turn + own)) - sin(TAU * own)); }}
vec3 sheet(vec3 c, float depth, float tone, float fall, float swell) {{
    float soft = 1.2 / high, inside = smoothstep(-soft, soft, depth), d = max(depth, 0.0);
    c *= 1.0 - exp(min(depth, 0.0) * 11.0) * 0.5 * (1.0 - inside);
    float f = exp(-d * fall);
    return mix(c, paint(tone * (0.3 + 0.75 * f) + swell * f) + exp(-d * 160.0) * 0.10 * (0.6 + swell * 4.0), inside);
}}
void light(inout vec3 c, inout float total, float dx, float dy, float tone) {{
    float w = exp(-(dx * dx + dy * dy) / 0.1296) + 1e-4;
    c += paint(tone) * w; total += w;
}}
float grain(vec2 p) {{ vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }}
void main() {{
    float x = qt_TexCoord0.x * wide, y = qt_TexCoord0.y;
    {lines}
    c *= 1.0 - 0.16 * smoothstep(0.55, 1.3, length(vec2((x - wide / 2.0) / wide * 1.7, (y - 0.5) * 1.3)));
    vec2 p = floor(vec2(x, y) * high);
    c += (grain(p) + grain(p + 71.0) - 1.0) * 0.014;
    fragColor = vec4(clamp(c, 0.0, 1.0), 1.0) * qt_Opacity;
}}
"""


def make(name, path, size):
    still(STILLS[name], path, *size)


def main(args):
    size = (1920, 1080)
    if "--size" in args:
        i = args.index("--size"); size = tuple(max(320, min(7680, int(n))) for n in args[i + 1].split("x")); del args[i:i + 2]
    if args == ["names"]:
        print("\n".join(STILLS))
    elif len(args) == 3 and args[0] == "one" and args[1] in STILLS:
        make(args[1], Path(args[2]), size)
    elif args == ["all"]:
        out = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "lumen/wallpapers"
        out.mkdir(parents=True, exist_ok=True)
        for name in STILLS:
            path = out / (name + ".jpg")
            if not path.exists():
                make(name, path, size)
            print(path, flush=True)
    elif args == ["live"]:
        out = Path(__file__).resolve().parents[1] / "shell/modules/background/live"
        out.mkdir(exist_ok=True)
        for name in LIVE:
            with tempfile.NamedTemporaryFile("w", suffix=".frag") as f:
                f.write(live(STILLS[name]))
                f.flush()
                subprocess.run([shutil.which("qsb-qt6") or shutil.which("qsb") or "qsb", "--glsl", "300 es,150", "-o", str(out / f"{name}.qsb"), f.name], check=True)
            print(out / f"{name}.qsb", flush=True)
        subprocess.run([shutil.which("qsb-qt6") or shutil.which("qsb") or "qsb", "--glsl", "300 es,150", "-o", str(out / "night.qsb"), str(out / "night.frag")], check=True)
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    os.environ.setdefault("OPENBLAS_NUM_THREADS", "1")     # (numpy loads later)
    if hasattr(os, "SCHED_IDLE"):
        os.sched_setscheduler(0, os.SCHED_IDLE, os.sched_param(0))      # only time nobody else wants
    try:
        main(sys.argv[1:])
    except ImportError as e:
        sys.exit(f"Needs {e.name}: sudo dnf install python3-numpy python3-pillow")
