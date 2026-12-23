#!/usr/bin/env python3
"""Texture quality tiers (texture-tiers-dec23, Patrick's idea).

Master high, degrade per device: High 2K / Medium 1K / Low 512
(detail layer 1K/512/256 — its Meshy crop is only ~420px, so 2K
would be fake upscale). Masters are NOT shipped: Meshy zips stay
with Patrick, Poly Haven 4K/2K downloads stay out of the APK
(CC0, dl.polyhaven.org clean_asphalt / road_damaged / concrete).
Only the downscaled tier variants ship; TextureTiers picks one
at arena build from the graphics level, so a low-end phone never
loads the 2K set into VRAM.

Hero set only (close-up read): Meshy container diff/normal,
wet ground diff + road normal, Meshy ground detail, barrier
concrete. Weapons/character already embed 1-2K maps in their
GLBs; atlases stay 1K (generated, no higher master).

Run: python3 tools/make_texture_tiers.py <container.zip> <ground.zip> <polyhaven_dir>
polyhaven_dir holds clean_asphalt_diff_2k.jpg, road_damaged_diff_2k.jpg,
road_damaged_nor_gl_2k.jpg, concrete_diff_2k.jpg, concrete_nor_gl_2k.jpg
(4K clean_asphalt master verified available; 2K is the High cap —
4K ETC2 is ~10.7MB VRAM per map, no phone tier earns that).
"""
import glob
import os
import sys
import tempfile
import zipfile

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEX = os.path.join(ROOT, "assets/textures")


def save(im, name, q=88):
    out = os.path.join(TEX, name)
    im.save(out, quality=q)
    print(name, im.size, os.path.getsize(out) // 1024, "KB")


def tiers(im, base, sizes=(2048, 1024, 512)):
    for s in sizes:
        tag = {2048: "2k", 1024: "1k", 512: "512", 256: "256"}[s]
        save(im.resize((s, s), Image.LANCZOS), f"{base}_{tag}.jpg")


def curve(v):  # same tone curve as make_meshy_container_textures
    return int(255 * 0.92 * (v / 255.0) ** 0.45)


def from_zip(zpath, match):
    with tempfile.TemporaryDirectory() as tmp:
        with zipfile.ZipFile(zpath) as z:
            z.extractall(tmp)
        for f in glob.glob(os.path.join(tmp, "**", "*.png"),
                           recursive=True):
            if match in os.path.basename(f):
                return Image.open(f).convert("RGB").copy()
    raise SystemExit(f"no {match} in {zpath}")


def main():
    container_zip, ground_zip, ph = sys.argv[1:4]
    # Container: Meshy master is 2K (not 4K — honest cap).
    diff = from_zip(container_zip, "texture.png").point(curve)
    tiers(diff, "meshy_container_diff")
    tiers(from_zip(container_zip, "normal"), "meshy_container_nor")
    # Ground detail: 420px crop mirror-tiled; 1K is the true cap.
    sys.path.insert(0, os.path.join(ROOT, "tools"))
    import make_meshy_ground_textures as mg
    import numpy as np
    for match, base in [("texture.png", "meshy_ground_detail_diff"),
                        ("normal", "meshy_ground_detail_nor")]:
        crop = from_zip(ground_zip, match).crop(mg.CROP)
        im = mg.mirror_tile(crop, 1024)
        a = np.asarray(im, dtype=np.float64) / 255.0
        if base.endswith("diff"):  # neutral multiply grain, as shipped
            lum = a.mean(2)
            g = np.clip(0.93 + (lum - lum.mean()) * 1.35, 0.62, 1.0)
            a = np.repeat(g[..., None], 3, axis=2)
        else:  # boost near-flat Meshy normal xy, renormalise
            xy = (a[..., :2] - 0.5) * 2.0 * 2.4
            z = np.sqrt(np.clip(1.0 - (xy ** 2).sum(2), 0.05, 1.0))
            a = np.dstack([xy * 0.5 + 0.5, z])
        im = Image.fromarray((np.clip(a, 0, 1) * 255).astype("uint8"))
        tiers(im, base, sizes=(1024, 512, 256))
    # Wet ground diff: regenerate recipe at 2K from 2K sources.
    # (make_ground_wet reads in-repo 1K; here we downscale-tier the
    # shipped 1K for Low and build High by re-running its recipe
    # functions at S=2048 against the 2K downloads.)
    import importlib.util
    spec = importlib.util.spec_from_file_location(
        "gw", os.path.join(ROOT, "tools/make_ground_wet.py"))
    gw = importlib.util.module_from_spec(spec)
    src = open(spec.origin).read().replace(
        'PH = "assets/textures/polyhaven/"', f'PH = "{ph}/"').replace(
        "clean_asphalt_diff_1k", "clean_asphalt_diff_2k").replace(
        "road_damaged_diff_1k", "road_damaged_diff_2k").replace(
        "S = 1024", "S = 2048").replace(
        "ground_wet_diff_1k", "ground_wet_diff_2k").replace(
        "ground_wet_rough_512", "ground_wet_rough_2k").replace(
        "smoothstep(16.0, 4.0", "smoothstep(32.0, 8.0").replace(
        "smoothstep(22.0, 14.0", "smoothstep(44.0, 28.0")
    exec(compile(src, spec.origin, "exec"),
         {"__name__": "gw2k", "__file__": spec.origin})
    os.remove(os.path.join(TEX, "ground_wet_rough_2k.jpg"))
    wet = Image.open(os.path.join(TEX, "ground_wet_diff_1k.jpg"))
    save(wet.resize((512, 512), Image.LANCZOS),
         "ground_wet_diff_512.jpg")
    # Road normal + barrier concrete straight from 2K masters.
    tiers(Image.open(os.path.join(ph, "road_damaged_nor_gl_2k.jpg")),
          "polyhaven/road_damaged_nor_gl")
    # Barrier concrete is a weathered derivative of road_damaged
    # (tools/make_concrete_weathered.py), not raw concrete: rerun
    # that recipe at 2K from the 2K master, then tier down.
    csrc = open(os.path.join(
        ROOT, "tools/make_concrete_weathered.py")).read().replace(
        'SRC = "assets/textures/polyhaven/"', f'SRC = "{ph}/"').replace(
        "road_damaged_diff_1k", "road_damaged_diff_2k").replace(
        "road_damaged_nor_gl_1k", "road_damaged_nor_gl_2k").replace(
        "S = 512", "S = 2048").replace(
        "concrete_weathered_512", "concrete_weathered_2k").replace(
        "concrete_weathered_nor_512", "concrete_weathered_nor_2k")
    exec(compile(csrc, "make_concrete_weathered", "exec"),
         {"__name__": "cw2k"})
    for base in ["concrete_weathered", "concrete_weathered_nor"]:
        im = Image.open(os.path.join(TEX, f"{base}_2k.jpg"))
        tiers(im, base, sizes=(1024, 512))


if __name__ == "__main__":
    main()
