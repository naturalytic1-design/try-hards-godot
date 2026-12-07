#!/usr/bin/env python3
"""Character bbox track (yellow-shirt segmentation, Stream I's method) for the
lying<->standing transitions, old vs new render. Reports bbox height/width/
area per frame; a melt shows as a height collapse + area dip mid-transition."""
import numpy as np
from PIL import Image
from pathlib import Path

ROOT = Path("/home/hatch/workspace/try-hards-godot")
NEW = ROOT / "out/b11_blended_frames"
OLD = ROOT / "out/b11_blended_frames_pre_blendfix"

def bbox(n, frames):
    im = np.asarray(Image.open(frames / f"frame_{n:04d}.png").convert("RGB")).astype(np.int16)
    r, g, b = im[..., 0], im[..., 1], im[..., 2]
    # yellow shirt: R and G high, B low, R slightly > G
    m = (r > 150) & (g > 120) & (b < 110) & (r - b > 80) & (g - b > 50)
    ys, xs = np.where(m)
    if len(xs) == 0:
        return (0, 0, 0)
    return (int(ys.max() - ys.min() + 1), int(xs.max() - xs.min() + 1), int(m.sum()))

windows = [("prone->stand (48.25s)", range(960, 981)),
           ("death fall (54.95s)", range(1095, 1121)),
           ("respawn get-up (57.15s)", range(1140, 1181)),
           ("prone entry fall (45.70s)", range(914, 951))]
for name, fr in windows:
    print(f"\n{name}")
    for n in fr:
        oh, ow, oa = bbox(n, OLD)
        nh, nw, na = bbox(n, NEW)
        flag = " <== MELT" if (nh < 80 and na < 600 and na > 0) else ""
        print(f"  f{n:4d} old h={oh:3d} w={ow:3d} a={oa:5d} | new h={nh:3d} w={nw:3d} a={na:5d}{flag}")
