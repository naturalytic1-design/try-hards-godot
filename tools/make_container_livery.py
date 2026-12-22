#!/usr/bin/env python3
"""Container livery + wet-ground derivatives from CC0 Poly Haven sets.

Containers (Patrick 2026-12-22, reference pic): the shipped panel
skin was Poly Haven rusty_painted_metal triplanar at 4.5 m tile --
brown streaks stretched over every livery, containers read as
washed curtains. Source instead: Poly Haven "Container Side" by
Dimitrios Savva (CC0, https://polyhaven.com/a/container_side), a
real corrugated container panel 1.9 m wide. Its green diffuse is
reduced to luminance detail (corrugation shading, scuffs) lifted
near-white so per-instance vertex tints carry saturated liveries
(blue/orange/offwhite/red like the reference); seeded weathering
adds vertical rust weep streaks, scratches and speckle. Normal +
roughness are the set's own maps at 512 (world cap; the panel is
not a half-screen surface like the ground).
Inputs vendored at assets/textures/polyhaven/container_side_*_512.jpg
(1K downloads downscaled; smallest useful option).

Ground (same order): reference is bright wet concrete/asphalt --
pale grey slabs, broad sky sheen, damp dark patches, aggregate.
Blend Clean Asphalt (fine aggregate, in repo) with Road Damaged
(cracks/patches) luminance, lift to wet-concrete value, cool cast.
Roughness derivative: damp patches drop roughness hard (wet film),
highs stay matte -- the wet read lives in the roughness map.
"""
import numpy as np
from PIL import Image, ImageFilter

PH = "assets/textures/polyhaven/"
rng = np.random.default_rng(20261222)
S = 512

def fbm(cells_list, seed):
    r = np.random.default_rng(seed)
    out = np.zeros((S, S))
    for cells, amp in cells_list:
        lat = r.random((cells, cells))
        ys = np.linspace(0, cells, S, endpoint=False)
        xs = np.linspace(0, cells, S, endpoint=False)
        y0 = np.floor(ys).astype(int); x0 = np.floor(xs).astype(int)
        fy = ys - y0; fx = xs - x0
        y1 = (y0 + 1) % cells; x1 = (x0 + 1) % cells
        top = lat[np.ix_(y0, x0)] * (1 - fx) + lat[np.ix_(y0, x1)] * fx
        bot = lat[np.ix_(y1, x0)] * (1 - fx) + lat[np.ix_(y1, x1)] * fx
        out += amp * (top * (1 - fy[:, None]) + bot * fy[:, None] - 0.5)
    return out

# --- Container livery albedo -------------------------------------
diff = Image.open(PH + "container_side_diff_512.jpg").convert("L")
g = np.asarray(diff, dtype=np.float64) / 255.0
# Corrugation shading is subtle in the scan (std ~0.01); stretch it
# so ribs model under the sun, keep mean near-white for tinting.
g = 0.90 + (g - g.mean()) * 2.6
g += fbm([(4, 0.05), (8, 0.035), (16, 0.022), (48, 0.012)], 7101)
g += rng.normal(0, 0.008, (S, S))                    # paint grain
# Vertical rust weep streaks (wrap in x; triplanar tile repeats,
# so no top/bottom grime band -- it would repeat mid-wall).
rust = np.zeros((S, S))
for _ in range(22):
    cx = rng.integers(0, S); w = rng.uniform(1.0, 3.5)
    a = rng.uniform(0.04, 0.16); y0 = rng.integers(0, S // 2)
    length = rng.uniform(60, 300)
    xs = np.arange(S); d = np.minimum(np.abs(xs - cx), S - np.abs(xs - cx))
    col = a * np.exp(-(d / w) ** 2)
    ys = np.arange(S)
    fade = np.clip(1.0 - np.maximum(ys - y0, 0) / length, 0, 1) \
        * (ys >= y0)
    rust += np.outer(fade, col)
rust = np.asarray(Image.fromarray((np.clip(rust,0,0.4)*255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(2.2)),dtype=np.float64)/255.0
# Scratches: short bright/dark strokes.
for _ in range(90):
    x, y = rng.integers(0, S, 2); ln = rng.integers(4, 42)
    ang = rng.uniform(0, 2 * np.pi); val = rng.uniform(-0.16, 0.13)
    for t in range(ln):
        xi = int(x + np.cos(ang) * t) % S; yi = int(y + np.sin(ang) * t) % S
        g[yi, xi] += val
g = np.clip(g, 0.30, 1.0)
# Rust tint: multiply toward brown where streaks run.
rgb = np.stack([g, g, g], axis=-1)
rust_col = np.array([0.42, 0.24, 0.13])
rgb = rgb * (1 - rust[..., None]) + rust_col * rust[..., None] * g[..., None]
img = Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8))
img.save("assets/textures/container_livery_512.jpg", quality=90)
print("livery mean", rgb.reshape(-1, 3).mean(0).round(3),
      "std", round(float(g.std()), 3))

# --- Wet ground albedo + roughness -------------------------------
clean = np.asarray(Image.open(PH + "clean_asphalt_diff_1k.jpg")
                   .convert("L").resize((1024, 1024), Image.LANCZOS),
                   dtype=np.float64) / 255.0
road = np.asarray(Image.open(PH + "road_damaged_diff_1k.jpg")
                  .convert("L").resize((1024, 1024), Image.LANCZOS),
                  dtype=np.float64) / 255.0
# Aggregate from clean asphalt, cracks/patches from road damaged.
agg = clean - np.asarray(Image.fromarray((clean * 255).astype(np.uint8))
                         .filter(ImageFilter.GaussianBlur(3)),
                         dtype=np.float64) / 255.0
lo, hi = np.percentile(road, [2, 98])
road_n = np.clip((road - lo) / (hi - lo), 0, 1)
g = 0.30 + 0.34 * road_n + agg * 1.15
# Damp patch field at tile scale (periodic via 512 fbm, upscaled).
damp = np.asarray(Image.fromarray(
    ((fbm([(3, 1.0), (6, 0.55), (12, 0.3)], 7102) + 0.5) * 255)
    .clip(0, 255).astype(np.uint8)).resize((1024, 1024), Image.BICUBIC),
    dtype=np.float64) / 255.0
g -= np.clip(damp - 0.52, 0, 1) * 0.16               # damp = darker
g = np.clip(g, 0.06, 0.92)
rgb = np.stack([g * 0.97, g * 1.0, g * 1.05], axis=-1)  # cool wet cast
Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8)).save(
    "assets/textures/ground_wet_diff_1k.jpg", quality=90)
print("ground mean", rgb.reshape(-1, 3).mean(0).round(3),
      "std", round(float(g.std()), 3))
# Roughness: wet film in damp lows (0.22), matte highs (0.78).
rough = 0.78 - np.clip(damp - 0.42, 0, 1) * 0.95
rough -= np.clip(0.35 - road_n, 0, 1) * 0.35         # cracks hold water
rough = np.clip(rough, 0.16, 0.88)
Image.fromarray((rough * 255).astype(np.uint8)).resize(
    (512, 512), Image.LANCZOS).save(
    "assets/textures/ground_wet_rough_512.jpg", quality=90)
print("rough mean", round(float(rough.mean()), 3),
      "min", round(float(rough.min()), 3))
