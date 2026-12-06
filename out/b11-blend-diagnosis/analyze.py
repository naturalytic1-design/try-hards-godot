#!/usr/bin/env python3
"""Analyse frame_deltas.csv: baselines, empirical join detection (label-band
spike), per-join and per-event verdicts, ranked spikes."""
import json, csv, statistics
import numpy as np
from pathlib import Path

OUT = Path("/home/hatch/workspace/try-hards-godot/out/b11-blend-diagnosis")
FPS = 20
segs = json.load(open(OUT / "schedule.json"))
events = json.load(open(OUT / "events.json"))

rows = list(csv.DictReader(open(OUT / "frame_deltas.csv")))
for r in rows:
    for k in r:
        r[k] = float(r[k])
    # reconstruct label+subtag band MAD from full vs masked
    r["band"] = (r["mad_full"] * 129600 - r["mad_masked"] * 104640) / 24960
    r["frame"] = int(r["pair_start_frame"])  # pair frame -> frame+1
    r["time"] = r["time_s"]
masked = np.array([r["mad_masked"] for r in rows])
full = np.array([r["mad_full"] for r in rows])
band = np.array([r["band"] for r in rows])
print(f"pairs={len(rows)} masked MAD: median={np.median(masked):.2f} "
      f"p90={np.percentile(masked,90):.2f} p99={np.percentile(masked,99):.2f} "
      f"max={masked.max():.2f}")
print(f"full MAD: median={np.median(full):.2f} p99={np.percentile(full,99):.2f} max={full.max():.2f}")
print(f"band MAD: median={np.median(band):.2f} p99={np.percentile(band,99):.2f} max={band.max():.2f}")

# --- Empirical joins: for each scheduled join, max band-MAD within +-0.6s ---
# pair (f -> f+1) at time f/FPS; join at time T is pair starting at frame round(T*FPS)
joins = []
for i in range(1, len(segs)):
    T = segs[i]["start"]
    cand = [r for r in rows if abs(r["time"] - T) <= 0.6]
    best = max(cand, key=lambda r: r["band"])
    joins.append({"join_idx": i, "sched_time": T, "pair_frame": best["frame"],
                  "actual_time": best["time"], "drift_frames": best["frame"] - int(round(T * FPS)),
                  "band": best["band"], "mad_masked": best["mad_masked"],
                  "mad_full": best["mad_full"],
                  "prev_label": segs[i-1]["label"], "next_label": segs[i]["label"]})
    # also the masked MAD of the 2 neighbouring pairs (label-free check)
print("\nJOIN DRIFT (frames, + = actual join later than nominal):")
print([j["drift_frames"] for j in joins])
print("total drift by end:", joins[-1]["drift_frames"], "frames")

# Baseline: steady in-segment windows. Use mid-segment frames of loco segs,
# excluding first/last 0.5s of each segment and excluding event windows.
def seg_of_time(t):
    for s in segs:
        if s["start"] <= t < s["end"]:
            return s
    return segs[-1]

def is_steady(r):
    s = seg_of_time(r["time"])
    if r["time"] - s["start"] < 0.6 or s["end"] - r["time"] < 0.6:
        return False
    if s["mode"] not in ("loco",):
        return False
    return True

steady = [r["mad_masked"] for r in rows if is_steady(r)]
print(f"\nSTEADY-LOCO baseline (mid-segment, loco only, n={len(steady)}): "
      f"median={np.median(steady):.2f} p90={np.percentile(steady,90):.2f} "
      f"p99={np.percentile(steady,99):.2f} max={max(steady):.2f}")
# per steady segment medians (mid-window)
print("\nMid-segment masked-MAD median by loco segment:")
for s in segs:
    if s["mode"] != "loco":
        continue
    vals = [r["mad_masked"] for r in rows
            if s["start"] + 0.6 <= r["time"] < s["end"] - 0.3]
    if vals:
        print(f"  seg{s['idx']:2d} {s['label'][:34]:34s} n={len(vals):2d} med={np.median(vals):5.2f} max={max(vals):5.2f}")

BASE = float(np.median(steady))
print(f"\nBASELINE (steady-loco median) = {BASE:.2f}")

def verdict(ratio, masked):
    if ratio < 2.0:
        return "smooth"
    if ratio < 3.5:
        return "elevated (visible motion, not a pop)"
    if ratio < 6.0:
        return "POP"
    return "SNAP / reads-as-cut"

# --- Per-join table (using actual join pair + neighbours) ---
print("\n=== JOINS (52) ===")
join_rows = []
for j in joins:
    f = j["pair_frame"]
    neigh = [r for r in rows if f - 2 <= r["frame"] <= f + 2]
    # peak masked in join pair and the following 2 pairs (blend lands over ~3 frames)
    peak = max(n["mad_masked"] for n in neigh)
    peak_r = max(neigh, key=lambda n: n["mad_masked"])
    ratio = peak / BASE
    join_rows.append({**j, "peak_masked_5f": peak, "peak_frame": peak_r["frame"],
                      "ratio": ratio, "verdict": verdict(ratio, peak)})
    print(f"join->{j['next_label'][:30]:30s} t={j['actual_time']:5.2f} "
          f"joinpair_masked={j['mad_masked']:5.2f} peak5f={peak:5.2f} x{BASE and ratio:.1f} {verdict(ratio, peak)}")

# --- Per-event table: peak masked MAD in [t, t+0.20s] (4 frames) vs baseline,
# using ACTUAL join frames to correct event times (drift = join drift of its segment) ---
drift_by_seg = {0: 0}
for j in joins:
    drift_by_seg[j["join_idx"]] = j["drift_frames"]
print("\n=== IN-SEGMENT EVENTS (73) ===")
event_rows = []
for e in events:
    seg_idx = e["seg"]
    t_corr = e["time"] + drift_by_seg.get(seg_idx, 0) / FPS
    win = [r for r in rows if t_corr - 0.001 <= r["time"] < t_corr + 0.20]
    if not win:
        event_rows.append({**e, "t_corr": t_corr, "peak": None, "ratio": None, "verdict": "UNMEASURED"})
        print(f"  {e['label'][:26]:26s} {e['kind']:20s} t={t_corr:5.2f} UNMEASURED")
        continue
    peak_r = max(win, key=lambda r: r["mad_masked"])
    peak = peak_r["mad_masked"]
    ratio = peak / BASE
    v = verdict(ratio, peak)
    event_rows.append({**e, "t_corr": t_corr, "peak": peak, "peak_frame": peak_r["frame"],
                       "ratio": ratio, "verdict": v})
    print(f"  seg{seg_idx:2d} {e['label'][:26]:26s} {e['kind']:18s} t={t_corr:5.2f} "
          f"peak={peak:5.2f} x{ratio:.1f} {v} :: {e['detail'][:60]}")

# --- Ranked spikes overall ---
print("\n=== TOP 40 MASKED-MAD PAIRS (all video) ===")
top = sorted(rows, key=lambda r: -r["mad_masked"])[:40]
for r in top:
    s = seg_of_time(r["time"])
    near_join = min(joins, key=lambda j: abs(j["actual_time"] - r["time"]))
    tag = ""
    if abs(near_join["actual_time"] - r["time"]) < 0.06:
        tag = f"JOIN->{near_join['next_label'][:24]}"
    else:
        evs = [e for e in events if abs((e["time"] + drift_by_seg.get(e["seg"], 0)/FPS) - r["time"]) < 0.26]
        tag = ("EVT:" + "; ".join(e["kind"] + "@" + e["label"][:18] for e in evs)) if evs else "steady?"
    print(f"  t={r['time']:6.2f} f={r['frame']:4d} masked={r['mad_masked']:6.2f} x{r['mad_masked']/BASE:5.1f} "
          f"full={r['mad_full']:6.2f} band={r['band']:6.2f} seg{s['idx']:2d} {s['label'][:24]:24s} {tag} "
          f"zones mc={r['z_mc']:.1f} ml={r['z_ml']:.1f} mr={r['z_mr']:.1f} tc={r['z_tc']:.1f} bc={r['z_bc']:.1f}")

json.dump({"baseline_steady_loco_median": BASE,
           "masked_p50": float(np.median(masked)), "masked_p90": float(np.percentile(masked, 90)),
           "masked_p99": float(np.percentile(masked, 99)), "masked_max": float(masked.max()),
           "joins": join_rows, "events": event_rows},
          open(OUT / "analysis.json", "w"), indent=1)
print("\nsaved analysis.json")
