#!/usr/bin/env python3
"""Matte painted-steel roughness for the Meshy container
(ground-sky-matte-dec23).

The shipped meshy_container_rough_512.jpg averaged 0.486
(p10 0.43 / p90 0.54): at roughness scalar 1.0 that is a shiny
panel, and the centre_lane right container read as a metallic
silver curtain against the reference matte cream/slate. Painted
steel roughness sits ~0.65-0.80. Godot multiplies scalar x map
and the scalar caps at 1.0, so the map itself is remapped:
out = 0.55 + 0.40 * in  (mean 0.49 -> 0.74, variation kept).
Idempotent guard: a map already averaging > 0.65 is left alone,
so re-running never double-lifts. Run from repo root.
"""
import numpy as np
from PIL import Image

PATH = "assets/textures/meshy_container_rough_512.jpg"
im = Image.open(PATH).convert("L")
a = np.asarray(im, dtype=np.float64) / 255.0
print("rough mean before", round(float(a.mean()), 3),
      "p10/p90", np.percentile(a, [10, 90]).round(3))
if a.mean() > 0.65:
    print("already matte-lifted; unchanged")
else:
    out = np.clip(0.55 + 0.40 * a, 0.0, 1.0)
    Image.fromarray((out * 255).astype(np.uint8)).save(PATH, quality=90)
    print("rough mean after", round(float(out.mean()), 3),
          "p10/p90", np.percentile(out, [10, 90]).round(3))
