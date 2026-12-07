#!/usr/bin/env python3
"""Stream J frame check: same method as Stream I (out/b11-blend-diagnosis),
re-run on the blend-fixed render. Reads the pre-stitch render frames
(out/b11_blended_frames/frame_%04d.png, 960x540, 20 fps).
Metrics per consecutive pair (k -> k+1): mad_full / mad_masked / 3x3 zones.
Differences vs I's measure.py:
  - OUT is out/b11-blend-check-j (I's data is untouched).
  - N is the ACTUAL frame count on disk (the nominal schedule undershoots
    by the float-drift frames; I's CSV missed the last ~0.5 s).
  - The float-accumulation schedule sim (first_frame_sim etc.) is generated
    here, reproducing the reel's _process exactly (warm-up call advances
    nothing, so the sim is unchanged from I's).
  - Event descriptions match the FIXED driver (settle + clip-played
    prone/respawn, HEAVY knockback fade, game mantle fades, no box hide).
"""
import re, json, csv
import numpy as np
from PIL import Image
from pathlib import Path

ROOT = Path("/home/hatch/workspace/try-hards-godot")
FRAMES = ROOT / "out/b11_blended_frames"
OUT = ROOT / "out/b11-blend-check-j"
OUT.mkdir(exist_ok=True)
FPS = 20
STEP = 1.0 / FPS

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
                 "first_frame": int(round(t * FPS)) + 1,
                 "last_frame": int(round((t + dur) * FPS))})
    t += dur
print(f"{len(segs)} segments, nominal total {t:.2f}s")

# --- 1b. Float-accumulation sim of the reel's _process ---
# _seg_elapsed += 0.05 per advancing call (float64, like GDScript float);
# segment ends when _seg_elapsed >= dur, then _seg_elapsed = 0.0.
# The warm-up call advances nothing, so the sim starts at logical frame 1.
sim = []
elapsed = 0.0
frame = 1  # next logical frame number (1-based; saved PNG #f shows S(f-1))
for s in segs:
    first = frame
    n = 0
    while True:
        elapsed += STEP
        frame += 1
        n += 1
        if elapsed >= s["dur"]:
            break
    elapsed = 0.0
    sim.append({**s, "frames_sim": n, "first_frame_sim": first,
                "last_frame_sim": first + n - 1, "start_sim": (first - 1) / FPS})
print(f"sim total frames={frame - 1} (last seg ends frame {sim[-1]['last_frame_sim']})")
with open(OUT / "schedule.json", "w") as f:
    json.dump(segs, f, indent=1)
with open(OUT / "schedule_sim.json", "w") as f:
    json.dump(sim, f, indent=1)

# --- 2. In-segment transition moments (from the FIXED _drive logic) ---
events = []
for s in sim:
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
        ev(0.0, "oneshot-fire", "MantleShot (game fades 0.10/0.20s, Stream J)")
    elif mode == "prone_in":
        ev(0.0, "settle", "blend bleeds to idle (0.5s) before the entry fires")
        ev(0.5, "oneshot-fire", "ProneEntryShot fires (fade-in 0.35s, Stream J)")
    elif mode == "prone_out":
        ev(0.0, "oneshot-fire", "ProneExitShot fires (LayToIdle forward, fade-in 0.08s)")
    elif mode == "hit":
        clip = re.search(r'"clip":\s*"([^"]+)"', p).group(1)
        fi = "0.17s HEAVY (Stream J)" if clip == "Hit_Knockback" else "0.08s"
        ev(0.0, "oneshot-fire", f"{clip} (fade-in {fi})")
    elif mode == "death":
        ev(0.0, "state-travel", "travel Dead (xfade 0.25s)")
    elif mode == "respawn":
        ev(0.0, "state-travel", "travel Respawn (get-up clip, AUTO+AT_END to Alive)")
    elif mode == "melee":
        ev(0.0, "oneshot-fire", "MeleeShot (fade-in 0.08s)")
    elif mode == "roll":
        ev(0.0, "oneshot-fire", "RollShot (fade-in 0.08s)")
    elif mode == "walk_box":
        ev(0.0, "move+yaw", "walk to ledge, yaw target set, camera override -> side view")
    if mode in ("walk_box", "mantle"):
        ev(0.0, "camera", "camera override -> side view (slew <=2.5 rad/s, eased)")
events.sort(key=lambda e: e["time"])
with open(OUT / "events.json", "w") as f:
    json.dump(events, f, indent=1)
print(f"{len(events)} in-segment events")

# --- 3. Frame deltas (all frames on disk) ---
def load_gray(n):
    im = Image.open(FRAMES / f"frame_{n:04d}.png").convert("L")
    im = im.resize((480, 270), Image.BILINEAR)
    return np.asarray(im, dtype=np.int16)

files = sorted(FRAMES.glob("frame_*.png"))
N = len(files)
assert N > 0, "no frames"
assert files[0].name == "frame_0001.png" and files[-1].name == f"frame_{N:04d}.png", "frame sequence not contiguous from 1"
print(f"frames 1..{N}")
prev = load_gray(1)
H, W = prev.shape
mask = np.ones((H, W), dtype=bool)
mask[:32, :] = False
mask[250:, :] = False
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
