#!/usr/bin/env python3
"""Analyse v2 — exact schedule.
Key facts established:
- Float-accumulation sim of _seg_elapsed reproduces exactly 1846 frames,
  so logical segment boundaries (first logical frame L_i) are exact.
- PNG #f shows state S(f-1) (viewport texture lags one _process), PNG #1 is
  blank. So a change first driven in logical frame L first appears in
  PNG #(L+1); the content-change pair is PNG #(L) -> PNG #(L+1),
  i.e. pair_start_frame == L, viewer time == L/20.
- Join i: pair_start_frame = L_i. Event at segment-local dt: logical frame
  j = smallest j with sum-of-j-STEPs >= dt (float sim), pair = L_i + j.
"""
import json, csv
import numpy as np
from pathlib import Path

OUT = Path("/home/hatch/workspace/try-hards-godot/out/b11-blend-diagnosis")
FPS = 20
segs = json.load(open(OUT / "schedule_sim.json"))
STEP = 1.0 / 20.0

rows = list(csv.DictReader(open(OUT / "frame_deltas.csv")))
for r in rows:
    for k in list(r):
        r[k] = float(r[k])
    r["frame"] = int(r["pair_start_frame"])
    r["band"] = (r["mad_full"] * 129600 - r["mad_masked"] * 104640) / 24960
by_frame = {r["frame"]: r for r in rows}
masked = np.array([r["mad_masked"] for r in rows])

def seg_frame_range(s):
    """PNG pair_start_frames whose content change belongs to segment s:
    pairs (L..L+n-1) i.e. first=L, last=L+n-1 (pair L+n-1 is S(L+n-2)->S(L+n-1),
    the last in-segment change; the next pair L+n is the following join)."""
    L = s["first_frame_sim"]
    return L, L + s["frames_sim"] - 1

def steady_vals(s, margin=6):
    lo, hi = seg_frame_range(s)
    return [by_frame[f]["mad_masked"] for f in range(lo + margin, hi - margin + 1)
            if f in by_frame]

# Baseline: steady loco mid-segments only
steady = []
for s in segs:
    if s["mode"] == "loco":
        steady += steady_vals(s)
BASE = float(np.median(steady))
print(f"BASELINE steady-loco median = {BASE:.2f} (n={len(steady)})  "
      f"p90={np.percentile(steady,90):.2f} max={max(steady):.2f}")
print("overall masked: median=%.2f p90=%.2f p99=%.2f max=%.2f (excl. pair 1: %.2f)" % (
    np.median(masked), np.percentile(masked, 90), np.percentile(masked, 99),
    masked.max(), np.median([r["mad_masked"] for r in rows if r["frame"] > 1])))

def verdict(ratio):
    if ratio < 2.0: return "smooth"
    if ratio < 3.5: return "elevated"
    if ratio < 6.0: return "POP"
    return "SNAP / reads-as-cut"

print("\nMid-segment steady masked-MAD median (loco segs):")
for s in segs:
    if s["mode"] != "loco":
        continue
    v = steady_vals(s)
    if v:
        print(f"  seg{s['idx']:2d} {s['label'][:36]:36s} med={np.median(v):5.2f} max={max(v):5.2f} n={len(v)}")

# --- Joins: exact pair = first logical frame of the new segment ---
print("\n=== JOINS (52, exact pairs) ===")
join_rows = []
for i in range(1, len(segs)):
    s = segs[i]
    L = s["first_frame_sim"]
    neigh = [by_frame[f] for f in range(L - 1, L + 3) if f in by_frame]
    peak_r = max(neigh, key=lambda r: r["mad_masked"])
    jp = by_frame[L]
    ratio = peak_r["mad_masked"] / BASE
    rec = {"join_idx": i, "pair_frame": L, "time": L / FPS,
           "join_pair_masked": jp["mad_masked"], "peak_masked": peak_r["mad_masked"],
           "peak_frame": peak_r["frame"], "ratio": ratio, "verdict": verdict(ratio),
           "prev": segs[i-1]["label"], "next": s["label"],
           "zones_peak": {k: peak_r[k] for k in
                          ["z_tl","z_tc","z_tr","z_ml","z_mc","z_mr","z_bl","z_bc","z_br"]}}
    join_rows.append(rec)
    print(f"->{s['label'][:32]:32s} t={L/FPS:6.2f} pair={jp['mad_masked']:6.2f} "
          f"peak={peak_r['mad_masked']:6.2f}@{peak_r['frame']} x{ratio:4.1f} {verdict(ratio)} "
          f"[mc={peak_r['z_mc']:.1f} ml={peak_r['z_ml']:.1f} mr={peak_r['z_mr']:.1f} tc={peak_r['z_tc']:.1f} bc={peak_r['z_bc']:.1f}]")

# --- Events: exact logical fire frame ---
def fire_frame(dt):
    el = 0.0; j = 0
    while el < dt - 1e-9:
        el += STEP; j += 1
    return j

print("\n=== IN-SEGMENT EVENTS (exact fire frames) ===")
events = json.load(open(OUT / "events.json"))
event_rows = []
for e in events:
    s = segs[e["seg"]]
    # parse dt back from event time minus segment nominal start
    dt = e["time"] - s["start"]
    j = fire_frame(dt)
    L = s["first_frame_sim"] + j
    win = [by_frame[f] for f in range(L, L + 4) if f in by_frame]
    peak_r = max(win, key=lambda r: r["mad_masked"])
    ratio = peak_r["mad_masked"] / BASE
    rec = {**e, "dt": dt, "fire_frame": L, "time_corr": L / FPS,
           "peak": peak_r["mad_masked"], "peak_frame": peak_r["frame"],
           "ratio": ratio, "verdict": verdict(ratio)}
    event_rows.append(rec)
    print(f"seg{e['seg']:2d} {e['label'][:26]:26s} {e['kind']:18s} dt={dt:4.2f} "
          f"t={L/FPS:6.2f} peak={peak_r['mad_masked']:6.2f}@{peak_r['frame']} x{ratio:4.1f} {verdict(ratio)} :: {e['detail'][:55]}")

# --- Top spikes overall (excluding the blank-frame pair 1) ---
print("\n=== TOP 30 MASKED PAIRS (excl. pair 1 blank-frame artifact) ===")
top = sorted([r for r in rows if r["frame"] > 1], key=lambda r: -r["mad_masked"])[:30]
for r in top:
    # which segment (logical) does this pair belong to?
    seg = None
    for s in segs:
        lo, hi = seg_frame_range(s)
        if lo - 1 <= r["frame"] <= hi:
            seg = s; break
    print(f"  t={r['time_s']:6.2f} pair={r['frame']:4d} masked={r['mad_masked']:6.2f} x{r['mad_masked']/BASE:5.1f} "
          f"band={r['band']:6.2f} seg{seg['idx'] if seg else '?'} {seg['label'][:28] if seg else ''} "
          f"[mc={r['z_mc']:.1f} ml={r['z_ml']:.1f} mr={r['z_mr']:.1f} tc={r['z_tc']:.1f} bc={r['z_bc']:.1f}]")

json.dump({"baseline": BASE, "joins": join_rows, "events": event_rows},
          open(OUT / "analysis2.json", "w"), indent=1)
print("\nsaved analysis2.json")
