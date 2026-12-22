#!/usr/bin/env python3
"""Weathered concrete derivative from in-repo CC0 Poly Haven sets.

Base: road_damaged_diff_1k (Dimitrios Savva, CC0) - the shipped
concrete_diff_512 has luminance std 0.008 (a flat sheet), so no
tint/vertex trick can make barriers read as concrete. This lifts
the road set's cracks/patches/stains into a pale grey concrete:
desaturate, percentile stretch, multi-octave mottling, aggregate
speckle, faint vertical rain streaks. Tileable: noise is periodic
(wrapped lattice), streaks wrap in x; base texture already tiles.
Normal: road_damaged_nor_gl_1k downscaled (crack relief).
"""
import numpy as np
from PIL import Image, ImageFilter

SRC = "assets/textures/polyhaven/"
rng = np.random.default_rng(20261222)
S = 512

base = Image.open(SRC + "road_damaged_diff_1k.jpg").convert("L").resize((S, S), Image.LANCZOS).filter(ImageFilter.GaussianBlur(1.6))
g = np.asarray(base, dtype=np.float64) / 255.0
lo, hi = np.percentile(g, [2, 98])
g = np.clip((g - lo) / (hi - lo), 0, 1)          # stretch flat contrast
g = 0.44 + 0.28 * g                              # pale concrete range

def fbm(cells_list):
    out = np.zeros((S, S))
    for cells, amp in cells_list:
        lat = rng.random((cells, cells))
        # periodic bilinear upsample
        ys = np.linspace(0, cells, S, endpoint=False)
        xs = np.linspace(0, cells, S, endpoint=False)
        y0 = np.floor(ys).astype(int); x0 = np.floor(xs).astype(int)
        fy = ys - y0; fx = xs - x0
        y1 = (y0 + 1) % cells; x1 = (x0 + 1) % cells
        top = lat[np.ix_(y0, x0)] * (1 - fx) + lat[np.ix_(y0, x1)] * fx
        bot = lat[np.ix_(y1, x0)] * (1 - fx) + lat[np.ix_(y1, x1)] * fx
        out += amp * (top * (1 - fy[:, None]) + bot * fy[:, None] - 0.5)
    return out

g += fbm([(4, 0.09), (8, 0.06), (16, 0.04), (32, 0.028), (64, 0.02)])
# aggregate speckle: fine grain + sparse dark/light pits
g += rng.normal(0, 0.016, (S, S))
pits = rng.random((S, S))
g[pits > 0.997] -= 0.10
g[pits < 0.002] += 0.12
# vertical rain streaks (wrap in x): narrow dark columns, soft in y
streak = np.zeros(S)
for _ in range(26):
    cx = rng.integers(0, S); w = rng.uniform(1.5, 5.0); a = rng.uniform(0.02, 0.07)
    xs = np.arange(S); d = np.minimum(np.abs(xs - cx), S - np.abs(xs - cx))
    streak -= a * np.exp(-(d / w) ** 2)
fade = np.linspace(1.0, 0.35, S)[:, None]        # stronger at top of tile
g += streak[None, :] * fade
g = np.clip(g, 0.05, 0.95)

# slight warm-grey cast; existing cool material tint cancels to grey
rgb = np.stack([g * 1.04, g * 1.00, g * 0.93], axis=-1)
img = Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8))
img.save("assets/textures/concrete_weathered_512.jpg", quality=88)
print("diff mean", rgb.reshape(-1, 3).mean(0).round(3),
      "lum std", round(float(g.std()), 3))

nor = Image.open(SRC + "road_damaged_nor_gl_1k.jpg").convert("RGB").resize((S, S), Image.LANCZOS)
nor.save("assets/textures/concrete_weathered_nor_512.jpg", quality=88)
print("normal saved")
