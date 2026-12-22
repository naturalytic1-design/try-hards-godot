#!/usr/bin/env python3
"""Pack ORM textures for the shared trim-sheet material set.

Patrick AAA guidance (2026-12-22): one packed ORM fetch instead of a
lone roughness fetch. For every Poly Haven set already in the repo
(CC0, 512 px derivatives in assets/textures/polyhaven/) this writes
<set>_orm_512.png next to the sources:

  R = ambient occlusion, DERIVED cavity AO (honest label: there is
      no geometry bake behind these sets). Cavity comes from the
      normal map (slope magnitude = crevice/rib walls) multiplied
      by a blurred albedo-luminance crevice term, wrap-blurred so
      the tile still wraps, then mean-normalised to ~0.92 so the
      map grounds detail without darkening the whole surface.
      Geometry-scale AO stays where it already lives: the baked
      contact-shadow/shadow-hull mesh in GraphicsAAA.add_static_gi
      plus High-tier SSAO. This R channel is micro-AO only.
  G = roughness, the set's existing Poly Haven rough map unchanged
      (material roughness scalar still multiplies it, exactly as
      before packing, so the graded look does not shift).
  B = metallic MASK in [0.3, 1.0] (0 for dielectric sets). The
      material metallic scalar stays authoritative and multiplies
      the mask, so one shared ORM serves every tint/use of a set.
      Mask = wear: smoother texels (low roughness) read as exposed
      metal under chipped paint, rough texels as paint/rust.

Wiring: GraphicsAAA.apply_orm() points ao_texture (R),
roughness_texture (G) and metallic_texture (B) at this one texture;
the tier registry drops all three below High (see graphics_aaa.gd).

Re-run after replacing any source map:
  python3 tools/make_orm_textures.py
"""
import os
import numpy as np
from PIL import Image, ImageFilter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
TEX = os.path.join(ROOT, "assets", "textures", "polyhaven")

# set -> (diff, nor, rough, metallic_mask_enabled)
# road_damaged diff/nor are 1k in-repo; ORM stays 512 like its rough.
SETS = {
    "asphalt":      ("asphalt_diff_512.jpg", "asphalt_nor_gl_512.jpg",
                     "asphalt_rough_512.jpg", False),
    "container":    ("container_diff_512.jpg", "container_nor_gl_512.jpg",
                     "container_rough_512.jpg", True),
    "concrete":     ("concrete_diff_512.jpg", "concrete_nor_gl_512.jpg",
                     "concrete_rough_512.jpg", False),
    "diamond":      ("diamond_diff_512.jpg", "diamond_nor_gl_512.jpg",
                     "diamond_rough_512.jpg", True),
    "planks":       ("planks_diff_512.jpg", "planks_nor_gl_512.jpg",
                     "planks_rough_512.jpg", False),
    "road_damaged": ("road_damaged_diff_1k.jpg", "road_damaged_nor_gl_1k.jpg",
                     "road_damaged_rough_512.jpg", False),
}
SIZE = 512


def load(name):
    img = Image.open(os.path.join(TEX, name)).convert("RGB")
    if img.size != (SIZE, SIZE):
        img = img.resize((SIZE, SIZE), Image.LANCZOS)
    return np.asarray(img).astype(np.float32) / 255.0


def wrap_blur(a, radius):
    """Gaussian blur that wraps at tile edges (3x3 tile, crop centre)."""
    img = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8))
    big = Image.new("L", (SIZE * 3, SIZE * 3))
    for i in range(3):
        for j in range(3):
            big.paste(img, (i * SIZE, j * SIZE))
    big = big.filter(ImageFilter.GaussianBlur(radius))
    centre = big.crop((SIZE, SIZE, SIZE * 2, SIZE * 2))
    return np.asarray(centre).astype(np.float32) / 255.0


def cavity_ao(diff, nor):
    nx = nor[..., 0] * 2.0 - 1.0
    ny = nor[..., 1] * 2.0 - 1.0
    slope = np.sqrt(nx * nx + ny * ny)          # 0 flat, ~1 steep wall
    ao = 1.0 - 0.62 * np.clip(slope, 0.0, 1.0) ** 1.5
    lum = diff @ np.array([0.299, 0.587, 0.114], dtype=np.float32)
    crevice = wrap_blur(lum, 3.0)
    ao *= np.clip(0.82 + 0.36 * (crevice - crevice.mean()), 0.72, 1.0)
    ao = wrap_blur(ao, 1.2)
    ao *= 0.92 / max(ao.mean(), 1e-4)           # mean-normalise
    return np.clip(ao, 0.42, 1.0)


def metallic_mask(rough, enabled):
    if not enabled:
        return np.zeros_like(rough)
    wear = np.clip((0.85 - rough) / 0.55, 0.0, 1.0)
    return 0.30 + 0.70 * wrap_blur(wear, 1.0)


def main():
    for name, (diff_f, nor_f, rough_f, metal) in SETS.items():
        diff, nor = load(diff_f), load(nor_f)
        rough = load(rough_f)[..., 0]
        orm = np.dstack([cavity_ao(diff, nor), rough,
                         metallic_mask(rough, metal)])
        out = os.path.join(TEX, f"{name}_orm_512.png")
        Image.fromarray((orm * 255).round().astype(np.uint8)).save(out)
        print(f"{name}: AO mean {orm[...,0].mean():.3f} "
              f"min {orm[...,0].min():.3f} | rough mean "
              f"{orm[...,1].mean():.3f} | metal-mask mean "
              f"{orm[...,2].mean():.3f} -> {os.path.relpath(out, ROOT)} "
              f"({os.path.getsize(out)//1024} KB)")


if __name__ == "__main__":
    main()
