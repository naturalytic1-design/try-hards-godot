#!/usr/bin/env python3
"""Blend diagnosis: full-frame-rate frame deltas for build11-blended-showcase.
Reads the pre-stitch render frames (out/b11_blended_frames/frame_%04d.png,
960x540, 20 fps) — pixel-identical to the MP4 source before x264.
Metrics per consecutive pair (k -> k+1):
  mad_full   : mean abs diff, grayscale, whole frame (incl. label band)
  mad_masked : same, excluding top label band (y<64) and bottom subtag (y>500)
  zone MADs  : 3x3 grid of the masked region, to localise (camera vs pose vs label)
Also ffmpeg scdet on the MP4 is run separately for cross-check.
"""
import re, json, csv, sys
import numpy as np
from PIL import Image
from pathlib import Path

ROOT = Path("/home/hatch/workspace/try-hards-godot")
FRAMES = ROOT / "out/b11_blended_frames"
OUT = ROOT / "out/b11-blend-diagnosis"
OUT.mkdir(exist_ok=True)
FPS = 20

# --- 1. Parse SEGS from the driver (no hand transcription) ---
src = (ROOT / "out/b11_blended_reel.gd").read_text()
m = re.search(r"const SEGS := \[(.*?)\n\]", src, re.S)
assert m, "SEGS not found"
rows = re.findall(r'\["([^"]+)",\s*([\d.]+),\s*"(\w+)",\s*(\{[^}]*\})\]', m.group(1))
segs = []
t = 0.0
for label, dur, mode, params in rows:
    dur = float(dur)
    segs.append({"idx": len(segs), "label": label, "dur": dur,
                 "start": t, "end": t + dur, "mode": mode, "params": params,
                 "first_frame": int(round(t * FPS)) + 1,   # 1-based
                 "last_frame": int(round((t + dur) * FPS))})
    t += dur
print(f"{len(segs)} segments, total {t:.2f}s, last frame {segs[-1]['last_frame']}")
with open(OUT / "schedule.json", "w") as f:
    json.dump(segs, f, indent=1)

# --- 2. In-segment transition moments (from _drive logic) ---
events = []  # (time, kind, detail)
for s in segs:
    st, mode, p = s["start"], s["mode"], s["params"]
    def ev(dt, kind, detail):
        events.append({"time": st + dt, "seg": s["idx"], "label": s["label"],
                       "kind": kind, "detail": detail})
    if mode in ("loco", "turn"):
        ev(0.0, "blend-step", f"speed/yaw/crouch target -> {p}")
    elif mode == "slide":
        hold = float(re.search(r'"hold":\s*([\d.]+)', p).group(1)) if "hold" in p else 1.0
        ev(0.0, "oneshot-fire", "SlideStartShot (fade-in 0.08s)")
        ev(0.7, "oneshot-fire", "SlideLoopShot (fade-in 0.08s)")
        ev(0.7 + hold, "oneshot-fire+fadeout", "SlideExitShot fires, SlideLoopShot FADE_OUT (0.25s)")
    elif mode == "jump":
        ninja = "true" in p.split('"ninja":')[1].split(",")[0] if '"ninja"' in p else False
        sl = 0.97 if ninja else 1.33
        ev(0.0, "oneshot-fire", ("NinjaStartShot" if ninja else "JumpStartShot") + " (fade-in 0.08s)")
        ev(sl - 0.2, "oneshot-fire", "JumpLoopShot (fade-in 0.08s)")
        ev(sl + 0.7, "oneshot-fire+fadeout", ("NinjaLandShot" if ninja else "JumpLandShot") + " fires, JumpLoopShot FADE_OUT (0.25s)")
    elif mode == "fire":
        ev(0.0, "oneshot-fire", "FireShot #1 (fade-in 0.08s) + recoil kick")
        if '"count": 2' in p:
            ev(0.7, "oneshot-fire", "FireShot #2 (fade-in 0.08s) + recoil kick")
    elif mode == "aim":
        ev(0.0, "oneshot-fire", "AimShot (fade-in 0.08s, held)")
    elif mode == "aim_out":
        ev(0.0, "oneshot-fadeout", "AimShot FADE_OUT (0.15s)")
    elif mode == "reload":
        ev(0.0, "oneshot-fire", "ReloadShot (fade-in 0.10s)")
    elif mode == "mantle":
        ev(0.0, "oneshot-fire", "MantleShot (fade-in 0.08s in reel; game uses 0.10s)")
    elif mode == "prone_in":
        ev(0.0, "state-travel", "travel Prone (xfade 0.15s)")
    elif mode == "prone_out":
        ev(0.0, "state-travel", "travel Alive (xfade 0.25s, lying->standing)")
    elif mode == "hit":
        clip = re.search(r'"clip":\s*"([^"]+)"', p).group(1)
        ev(0.0, "oneshot-fire", f"{clip} (fade-in 0.08s)")
    elif mode == "death":
        ev(0.0, "state-travel", "travel Dead (xfade 0.25s)")
    elif mode == "respawn":
        ev(0.0, "state-travel", "travel Alive (xfade 0.25s, dead->standing)")
    elif mode == "melee":
        ev(0.0, "oneshot-fire", "MeleeShot (fade-in 0.08s)")
    elif mode == "roll":
        ev(0.0, "oneshot-fire", "RollShot (fade-in 0.08s)")
    elif mode == "walk_box":
        ev(0.0, "move+yaw", "walk to ledge, yaw target set, camera override -> side view")
    if s["label"].startswith("7  LAND"):
        ev(0.0, "set-change", "ledge box hidden (visible=false)")
    if mode in ("walk_box", "mantle"):
        ev(0.0, "camera", "camera override -> side view (slew <=2.5 rad/s)")
events.sort(key=lambda e: e["time"])
with open(OUT / "events.json", "w") as f:
    json.dump(events, f, indent=1)
print(f"{len(events)} in-segment events")

# --- 3. Frame deltas ---
def load_gray(n):
    im = Image.open(FRAMES / f"frame_{n:04d}.png").convert("L")
    im = im.resize((480, 270), Image.BILINEAR)
    return np.asarray(im, dtype=np.int16)

N = segs[-1]["last_frame"]
print(f"frames 1..{N}")
prev = load_gray(1)
H, W = prev.shape  # 270x480
# masked region: exclude top label band (y<32 at half-res ~64 full) and bottom subtag (y>250)
mask = np.ones((H, W), dtype=bool)
mask[:32, :] = False
mask[250:, :] = False
# 3x3 zones over the masked region (rows y 32..250, cols thirds)
rows = []
with open(OUT / "frame_deltas.csv", "w", newline="") as f:
    w = csv.writer(f)
    w.writerow(["pair_start_frame", "pair_end_frame", "time_s",
                "mad_full", "mad_masked",
                "z_tl", "z_tc", "z_tr", "z_ml", "z_mc", "z_mr", "z_bl", "z_bc", "z_br"])
    for k in range(2, N + 1):
        cur = load_gray(k)
        d = np.abs(cur - prev).astype(np.float32)
        mad_full = float(d.mean())
        mad_masked = float(d[mask].mean())
        sub = d[32:250, :]
        zh, zw = sub.shape[0] // 3, sub.shape[1] // 3
        zones = []
        for r in range(3):
            for c in range(3):
                zones.append(float(sub[r*zh:(r+1)*zh if r < 2 else None,
                                      c*zw:(c+1)*zw if c < 2 else None].mean()))
        w.writerow([k - 1, k, (k - 1) / FPS,
                    f"{mad_full:.3f}", f"{mad_masked:.3f}"] +
                   [f"{z:.3f}" for z in zones])
        rows.append((k - 1, k, (k - 1) / FPS, mad_full, mad_masked, zones))
        prev = cur
        if k % 400 == 0:
            print(f"  ... frame {k}")
print("done", len(rows))
