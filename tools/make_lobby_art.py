#!/usr/bin/env python3
"""Lobby twin art: dusk-graded crops of REAL in-engine map renders
(out/map-visual, out/map2) -> assets/ui/lobby/*.jpg.
No generated imagery: the backdrop/thumbs are the shipped maps,
colour-graded to the reference's cinematic dusk (dark blue-grey sky,
warm orange horizon glow, vignette) so the lobby reads as one scene.
Run: python3 tools/make_lobby_art.py
"""
from PIL import Image, ImageEnhance, ImageFilter
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets/ui/lobby")
os.makedirs(OUT, exist_ok=True)


def dusk(img, dark=0.55, warm=0.55, glow_y=0.42):
    img = img.convert("RGB")
    w, h = img.size
    img = ImageEnhance.Brightness(img).enhance(dark)
    img = ImageEnhance.Color(img).enhance(0.82)
    img = ImageEnhance.Contrast(img).enhance(1.12)
    px = img.load()
    for y in range(h):
        t = y / h
        # sky: push blue-grey dark; horizon band: warm orange glow
        glow = max(0.0, 1.0 - abs(t - glow_y) * 3.2) ** 2
        for x in range(w):
            r, g, b = px[x, y]
            u = x / w
            centre = max(0.0, 1.0 - abs(u - 0.55) * 1.6)
            r = min(255, r * (1 + warm * glow * centre) + 70 * warm * glow * centre)
            g = g * (1 + 0.18 * warm * glow * centre)
            b = b * (1 - 0.35 * glow) + (18 if t < glow_y else 0)
            if t < 0.38:
                sky = 0.45 + t * 1.1
                r, g, b = r * sky, g * sky, b * (sky + 0.12)
            # vignette + floor falloff
            v = 1 - 0.45 * max(0.0, (abs(u - 0.5) * 2) ** 2 + (abs(t - 0.5) * 2) ** 2 - 0.7)
            if t > 0.8:
                v *= 1 - (t - 0.8) * 1.6
            px[x, y] = (int(r * v), int(g * v), int(b * v))
    return img


def save(img, name, size):
    img = img.resize(size, Image.LANCZOS)
    img.save(os.path.join(OUT, name), quality=86)
    print(name, size)


centre = Image.open(os.path.join(ROOT, "out/map-visual/final-centre_lane.jpg"))
apron = Image.open(os.path.join(ROOT, "out/map2/final-apron_crane.jpg"))
overview = Image.open(os.path.join(ROOT, "out/map-visual/final-overview.jpg"))
dock_over = Image.open(os.path.join(ROOT, "out/map2/final-overview.jpg"))
flank = Image.open(os.path.join(ROOT, "out/map-visual/final-flank_north.jpg"))

# Backdrop: centre-lane containers, heavily graded; blur slightly so
# the 3D operator + glass panels sit in front of it.
save(dusk(centre, dark=0.34, warm=0.95).filter(ImageFilter.GaussianBlur(2.0)),
     "backdrop.jpg", (1600, 900))
save(dusk(centre.crop((150, 80, 1450, 820)), dark=0.46, warm=0.85),
     "thumb_shipment.jpg", (800, 428))
save(dusk(apron, dark=0.5, warm=0.65), "thumb_drydock.jpg", (800, 428))
save(dusk(flank, dark=0.44, warm=0.85), "thumb_ffa.jpg", (800, 428))
save(dusk(flank.crop((200, 100, 1500, 850)), dark=0.4, warm=0.95),
     "thumb_progress.jpg", (640, 428))
save(dusk(centre.crop((450, 60, 1250, 760)), dark=0.36, warm=0.8),
     "thumb_operator.jpg", (640, 428))
