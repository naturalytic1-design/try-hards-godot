#!/usr/bin/env python3
"""Generate the warm-film colour LUT strip.

aaa-orm-trim (2026-12-22); env-dec22 cooler retune. The Environment adjustment sliders
(brightness/contrast/saturation) cannot split-tone; this LUT adds
what they cannot, on top of the existing grade-dec22 values:
cool-teal shadows, only a whisper of warm highlight, a gentle filmic S-curve and
soft highlight rolloff. Deliberately subtle — the grade already
carries contrast 1.12 / saturation 0.84, the LUT must not double
it into a filter look. No yellow cast: warmth is red-over-blue in
highlights only, shadows go teal.

Format PROVEN by tools/aaa_lut_decal_probe (llvmpipe,
gl_compatibility): adjustment_color_correction is a per-channel
1D LUT. A 256x1 identity ramp returns the input colour; 3D LUT
strips (256x16, 1024x32) scramble channels (green sampled to 0).
So this writes a 256x1 strip whose R/G/B rows are the film()
transform of a grey ramp — per-channel split-tone curves.

  python3 tools/make_warm_film_lut.py
"""
import os
import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "assets", "textures", "warm_film_lut.png")


def film(rgb):
    """Display-referred warm-film transform, rgb in [0,1]^3."""
    lum = rgb @ np.array([0.2126, 0.7152, 0.0722])
    # Gentle S-curve around 0.45 (contrast the sliders already set
    # is not doubled: slope at mid ~1.06).
    x = np.clip(rgb, 0.0, 1.0)
    curved = x + 0.070 * x * (1.0 - x) * (x - 0.45) * 2.0  # vibrancy-dec22: gentle S back (0.035 read dull, pre-soften harsh was higher)
    out = np.clip(curved, 0.0, 1.0)
    # Split tone: teal shadows, warm highlights, neutral mids.
    shadow_w = np.clip(1.0 - lum * 2.2, 0.0, 1.0)[..., None]
    high_w = np.clip((lum - 0.55) * 2.2, 0.0, 1.0)[..., None]
    out *= 1.0 + shadow_w * np.array([-0.045, 0.005, 0.055])  # vibrancy-dec22 teal shadows, less grey-blue wash
    out *= 1.0 + high_w * np.array([0.040, 0.010, -0.035])  # vibrancy-dec22 warm highlights like ref sun
    # Slight desaturation of the most saturated texels only
    # (filmic highlight desat), mids untouched.
    lum2 = (out @ np.array([0.2126, 0.7152, 0.0722]))[..., None]
    sat_w = np.clip((lum - 0.6) * 1.8, 0.0, 0.22)[..., None]  # vibrancy-dec22 keep highlight colour
    out = out * (1.0 - sat_w) + lum2 * sat_w
    # Warm-black lift + soft highlight rolloff.
    out = out * 0.980 + np.array([0.014, 0.015, 0.018])  # vibrancy-dec22 deeper blacks for richness, still lifted off crush
    out = 1.0 - (1.0 - np.clip(out, 0.0, 1.0)) ** 1.0  # shadow-grade-dec22: no extra mid lift, exposure/ambient own it
    return np.clip(out, 0.0, 1.0)


def strip():
    """256x1 per-channel curves: film() of a grey ramp."""
    axis = np.linspace(0.0, 1.0, 256)
    grey = np.dstack([axis, axis, axis])[0]
    return (film(grey) * 255).round().astype(np.uint8)[None, :, :]


def main():
    img = strip()
    Image.fromarray(img).save(OUT)
    for v in (0, 32, 64, 128, 192, 255):
        print(f"  in {v:3d} -> R{img[0, v, 0]:3d} "
              f"G{img[0, v, 1]:3d} B{img[0, v, 2]:3d}")
    print(f"warm-film LUT 256x1 per-channel -> "
          f"{os.path.relpath(OUT, ROOT)} ({os.path.getsize(OUT)} B)")


if __name__ == "__main__":
    main()
