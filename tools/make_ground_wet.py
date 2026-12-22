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
g = 0.26 + 0.26 * road_n # r3 lift toward reference grey # ground-texture-dec22 r2 lift: r1 rendered near-black tar ** 1.10 + agg * 1.20 # r3: ref fg median ~0.38 sunlit wet; r2 median 0.145 too dark
# ground-texture-dec22 (Patrick: "ground looks painted, not
# textured"): the old recipe's only grain was sub-cm speckle
# (agg above), which mip/aniso blur erases at eye height and
# grazing angle, leaving smooth blotches = paint. Add the
# missing MID scale from the same CC0 scan: 1-7 cm aggregate
# clumps and 3-12 cm patchiness (band-pass of Clean Asphalt),
# sized to survive mips at 3.5 m/tile.
def band(src, lo, hi):
    a = np.asarray(Image.fromarray((src * 255).astype(np.uint8))
                   .filter(ImageFilter.GaussianBlur(lo)),
                   dtype=np.float64) / 255.0
    b = np.asarray(Image.fromarray((src * 255).astype(np.uint8))
                   .filter(ImageFilter.GaussianBlur(hi)),
                   dtype=np.float64) / 255.0
    return a - b
g += band(clean, 1.2, 7.0) * 1.25 # r3 # r2: 2.6 read as granite speckle   # aggregate clumps
g += band(clean, 5.0, 26.0) * 1.2  # worn patchiness
g += band(road_n, 2.0, 14.0) * 0.40 # crack/patch edges
# Broad tonal drift inside the tile (repair history).
g += fbm([(3, 0.045), (6, 0.03), (12, 0.016)], 7201)
# Elongated traffic-polish streaks (anisotropic: long in x).
g -= np.clip(fbm([((10, 2), 0.09), ((22, 4), 0.05)], 7202), 0, 1) * 0.55
# Damp field: darker + glossier (roughness below shares it).
damp = fbm([(3, 1.0), (6, 0.55), (12, 0.3)], 7203) + 0.5
wet = smoothstep(0.46, 0.78, damp)
g *= 1.0 - 0.26 * wet
# Oil blooms: thresholded second field, near-black brown.
# ground-texture-dec22: sharper oil edge (soft edge = paint).
oil = smoothstep(0.62, 0.72, fbm([(4, 1.0), (9, 0.5)], 7204) + 0.5)
g *= 1.0 - 0.38 * oil
# Cracks hold water: extra dark where the road scan is darkest.
crack = smoothstep(0.22, 0.05, road_n)
g *= 1.0 - 0.55 * crack
# Worn highlight lip beside cracks so they model, not print.
lip = np.clip(np.asarray(Image.fromarray((crack * 255).astype(np.uint8))
              .filter(ImageFilter.GaussianBlur(2.0)),
              dtype=np.float64) / 255.0 - crack, 0, 1)
g += lip * 0.10
# Sparse pale aggregate grains catching light through the wet film.
rng = np.random.default_rng(7205)
grain = (clean > np.percentile(clean, 97.5)).astype(np.float64)
g += grain * rng.uniform(0.02, 0.07, (S, S)) * (1.0 - wet * 0.7)
# Pits + exposed stones at 0.7-2 cm: dark pit with a pale
# stone shoulder offset up-left (sun side). Wrapped stamps so
# the tile stays seamless. Mid-scale speckle that reads in
# the foreground instead of airbrushed mottle.
for _ in range(1700):
    cy, cx = rng.integers(0, S, 2)
    r = int(rng.integers(1, 4))
    dark = rng.uniform(0.03, 0.09)
    pale = rng.uniform(0.03, 0.09)
    for dy in range(-r - 1, r + 2):
        for dx in range(-r - 1, r + 2):
            d2 = dx * dx + dy * dy
            if d2 <= r * r:
                g[(cy + dy) % S, (cx + dx) % S] -= dark
            elif dx < 0 and dy < 0 and d2 <= (r + 1) ** 2:
                g[(cy + dy) % S, (cx + dx) % S] += pale

# Slab joint on the tile border (wraps): dark seam ~5 cm at the
# 3.5 m tile, with a 2 cm worn bevel highlight just inside it so
# the joint models at grazing sun instead of reading as paint.
yy, xx = np.mgrid[0:S, 0:S]
edge = np.minimum(np.minimum(xx, S - 1 - xx), np.minimum(yy, S - 1 - yy))
# ground-texture-dec22: wider joint so it reads at distance.
seam = smoothstep(16.0, 4.0, edge.astype(np.float64))
bevel = smoothstep(22.0, 14.0, edge.astype(np.float64)) * (1.0 - seam)
g = g * (1.0 - 0.55 * seam) + 0.04 * seam # r2 joint seam, not tar line
g += 0.08 * bevel * (1.0 - wet * 0.5) # r2 joint bevel must read at eye height
g = np.clip(g, 0.02, 0.62)

# Warm grey-brown dry cast; damp/oil areas cool toward slate.
warm = np.array([1.13, 1.0, 0.88]) # r3 # r2 grey-BROWN (r1 went blue-black) # ground-texture-dec22 grey-brown wet concrete, was [1.18,1,0.78] = brown paint (Patrick)
cool = np.array([0.95, 1.0, 1.05])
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
rough += fbm([(16, 0.11), (40, 0.09), (90, 0.07)], 7206) # ground-texture-dec22 stronger breakup: smooth sheen read as paint
rough = np.clip(rough, 0.40, 0.90) # ground-texture-dec22 lows up: wet sheen kept, mirror pool gone (glare cap)
Image.fromarray((rough * 255).astype(np.uint8)).resize(
    (512, 512), Image.LANCZOS).save(
    "assets/textures/ground_wet_rough_512.jpg", quality=90)
print("rough mean", round(float(rough.mean()), 3),
      "p10/p90", np.percentile(rough, [10, 90]).round(3))
