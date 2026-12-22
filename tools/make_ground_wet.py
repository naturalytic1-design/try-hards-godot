#!/usr/bin/env python3
"""Dark wet-slab ground derivatives (ground-twin-dec22).

Patrick vs the reference frame: the yard floor is DARK wet
concrete/asphalt -- dark grey-brown slabs, glossy sky-sheen
streaks, puddle reflections, large slab joints, oil/tire stains.
The previous derivative (in make_container_livery.py) deliberately
lifted the floor to pale wet concrete (mean 0.47 sRGB); combined
with the detail-albedo MIX bypassing the vertex tint it rendered
washed white-grey (foreground median luminance 0.61 vs ~0.30 in
the reference). This tool replaces that recipe; the livery tool
no longer writes ground textures.

Sources are the in-repo CC0 Poly Haven sets: Clean Asphalt (fine
aggregate) + Road Damaged (cracks/patches), both by Dimitrios
Savva / Charlotte Baglioni (CC0, see CREDITS.md).

Outputs (same paths/sizes as before, zero VRAM change):
  assets/textures/ground_wet_diff_1k.jpg   dark slab albedo,
    mean ~0.20 sRGB, warm grey-brown, damp/oil darkening, and a
    slab joint baked on the tile border. The material tiles it
    at 3.5 m world-triplanar, so the baked joint is a continuous
    3.5 m slab grid; the geometry joints in _add_ground sit on
    every second line (7 m) and deepen it.
  assets/textures/ground_wet_rough_512.jpg wet-film roughness:
    damp lows ~0.15-0.25 mirror the sky, dry highs ~0.75.
Run from repo root: python3 tools/make_ground_wet.py
"""
import numpy as np
from PIL import Image, ImageFilter

PH = "assets/textures/polyhaven/"
S = 1024


def fbm(cells_list, seed, size=S):
    """Periodic value-noise fbm in roughly [-0.5, 0.5]."""
    r = np.random.default_rng(seed)
    out = np.zeros((size, size))
    for cells, amp in cells_list:
        if isinstance(cells, tuple):
            cy, cx = cells
        else:
            cy = cx = cells
        lat = r.random((cy, cx))
        ys = np.linspace(0, cy, size, endpoint=False)
        xs = np.linspace(0, cx, size, endpoint=False)
        y0 = np.floor(ys).astype(int)
        x0 = np.floor(xs).astype(int)
        fy = ys - y0
        fx = xs - x0
        y1 = (y0 + 1) % cy
        x1 = (x0 + 1) % cx
        top = lat[np.ix_(y0, x0)] * (1 - fx) + lat[np.ix_(y0, x1)] * fx
        bot = lat[np.ix_(y1, x0)] * (1 - fx) + lat[np.ix_(y1, x1)] * fx
        out += amp * (top * (1 - fy[:, None]) + bot * fy[:, None] - 0.5)
    return out


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


clean = np.asarray(Image.open(PH + "clean_asphalt_diff_1k.jpg")
                   .convert("L").resize((S, S), Image.LANCZOS),
                   dtype=np.float64) / 255.0
road = np.asarray(Image.open(PH + "road_damaged_diff_1k.jpg")
                  .convert("L").resize((S, S), Image.LANCZOS),
                  dtype=np.float64) / 255.0
lo, hi = np.percentile(road, [2, 98])
road_n = np.clip((road - lo) / (hi - lo), 0, 1)
# Fine aggregate: clean-asphalt high frequencies only.
agg = clean - np.asarray(
    Image.fromarray((clean * 255).astype(np.uint8))
    .filter(ImageFilter.GaussianBlur(2.5)), dtype=np.float64) / 255.0

# Dark wet slab base: mean ~0.18, cracks fall to near-black.
g = 0.19 + 0.30 * road_n ** 1.10 + agg * 1.20 # r3: ref fg median ~0.38 sunlit wet; r2 median 0.145 too dark
# Broad tonal drift inside the tile (repair history).
g += fbm([(3, 0.045), (6, 0.03), (12, 0.016)], 7201)
# Elongated traffic-polish streaks (anisotropic: long in x).
g -= np.clip(fbm([((10, 2), 0.09), ((22, 4), 0.05)], 7202), 0, 1) * 0.55
# Damp field: darker + glossier (roughness below shares it).
damp = fbm([(3, 1.0), (6, 0.55), (12, 0.3)], 7203) + 0.5
wet = smoothstep(0.46, 0.78, damp)
g *= 1.0 - 0.26 * wet
# Oil blooms: thresholded second field, near-black brown.
oil = smoothstep(0.60, 0.80, fbm([(4, 1.0), (9, 0.5)], 7204) + 0.5)
g *= 1.0 - 0.38 * oil
# Cracks hold water: extra dark where the road scan is darkest.
crack = smoothstep(0.22, 0.05, road_n)
g *= 1.0 - 0.45 * crack
# Sparse pale aggregate grains catching light through the wet film.
rng = np.random.default_rng(7205)
grain = (clean > np.percentile(clean, 97.5)).astype(np.float64)
g += grain * rng.uniform(0.02, 0.07, (S, S)) * (1.0 - wet * 0.7)

# Slab joint on the tile border (wraps): dark seam ~5 cm at the
# 3.5 m tile, with a 2 cm worn bevel highlight just inside it so
# the joint models at grazing sun instead of reading as paint.
yy, xx = np.mgrid[0:S, 0:S]
edge = np.minimum(np.minimum(xx, S - 1 - xx), np.minimum(yy, S - 1 - yy))
seam = smoothstep(13.0, 3.0, edge.astype(np.float64))
bevel = smoothstep(22.0, 14.0, edge.astype(np.float64)) * (1.0 - seam)
g = g * (1.0 - 0.72 * seam) + 0.028 * seam
g += 0.085 * bevel * (1.0 - wet * 0.5) # r2 joint bevel must read at eye height
g = np.clip(g, 0.02, 0.62)

# Warm grey-brown dry cast; damp/oil areas cool toward slate.
warm = np.array([1.18, 1.0, 0.78]) # r3 grey-BROWN: blue fill/ambient cools it in render (r2 fg B>R)
cool = np.array([0.94, 1.0, 1.08])
cast = warm[None, None, :] * (1 - wet[..., None] * 0.30) \
    + cool[None, None, :] * (wet[..., None] * 0.30)
rgb = np.clip(g[..., None] * cast, 0, 1)
Image.fromarray((rgb * 255).astype(np.uint8)).save(
    "assets/textures/ground_wet_diff_1k.jpg", quality=90)
lum = rgb.mean(2)
print("ground mean", rgb.reshape(-1, 3).mean(0).round(3),
      "lum std", round(float(lum.std()), 3),
      "p10/p90", np.percentile(lum, [10, 90]).round(3))

# Roughness: wet film in damp lows mirrors sky (0.15-0.25),
# cracks hold water, dry aggregate stays matte (~0.75).
rough = 0.82 - 0.38 * wet - 0.12 * crack - 0.10 * oil # r3: streaky sheen, no mirror pool
rough += fbm([(16, 0.09), (40, 0.06), (90, 0.04)], 7206) # r3 fine breakup kills glint pool
rough = np.clip(rough, 0.34, 0.88)
Image.fromarray((rough * 255).astype(np.uint8)).resize(
    (512, 512), Image.LANCZOS).save(
    "assets/textures/ground_wet_rough_512.jpg", quality=90)
print("rough mean", round(float(rough.mean()), 3),
      "p10/p90", np.percentile(rough, [10, 90]).round(3))
