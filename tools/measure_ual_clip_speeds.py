#!/usr/bin/env python3
"""Measure TRUE ground speed of locomotion clips in the UAL GLBs (Stream B, BUILD 11). Same foot-travel method as measure_clip_speeds.py, retargeted to UAL bone names (pelvis/foot_l/foot_r).

Pure stdlib (struct, json, math). No Godot, no pip installs.

Method
------
The GLBs are IN-PLACE clips: the Hips node never travels (its local
translation stays within ~5 cm of the rest pose), so there is no root
motion to read off the Hips track. Ground speed is therefore derived
from the feet, exactly as a planted foot dictates it:

  * Sample the global (world-space) transforms of Hips, LeftFoot and
    RightFoot at 240 Hz by composing the node hierarchy (SmartRigArmature
    -> ... -> Hips / UpLeg -> Leg -> Foot), interpolating translation
    (lerp) and rotation (nlerp) tracks. The FULL leg chain's tracks are
    loaded: using only the foot node's own tracks leaves the thigh/shin
    rotations at their static rest pose and the feet barely move.
    Quaternion keys flip hemisphere between keyframes (q == -q), so the
    sign is corrected per interpolation interval.
  * Travel axis = dominant eigenvector of the 2x2 covariance of the
    foot-minus-hips horizontal offsets (both feet pooled). For forward
    clips this is the fore-aft axis; for strafe clips it is lateral.
  * Foot strike = the instant a foot reaches its maximum forward offset
    relative to the hips (peak of the projected foot-hips signal). The
    foot plants ahead of the body at that instant.
  * Step length = mean over strikes of (projected offset of the striking
    foot MINUS projected offset of the other foot) at the strike instant.
    The other foot is still behind the body then, and the hips advance
    exactly that separation before the next strike -- so this separation
    IS one step. (The foot's full swing range is larger: the planted foot
    keeps travelling backward relative to the hips past the next strike
    until toe-off, so range overestimates step length by ~10-20%.)
  * Cadence = strikes per second (peaks of both feet pooled).
    Cross-checked against the hips vertical-bob minima (one bob per
    step) -- an independent signal.
  * Implied ground speed v = step length x cadence (m/s).
  * Hips method (cross-check): net horizontal displacement of the Hips
    between clip start and end, divided by duration. For these in-place
    clips this is ~0 by construction; it is reported so a root-motion
    clip would be caught if one ever appears.

A clip is flagged when the peak cadence and the bob cadence disagree by
>15%, when the swing range exceeds the step length by >25% (the expected
toe-off overshoot is ~10-20%), or when a clip looks like locomotion but
has no usable foot/hips track. Foot-Y minima are NOT used for cadence:
the planted foot's Y is a long flat valley with small wiggles, so a
naive minima detector counts several false strikes per stance.

Usage:
    python3 measure_clip_speeds.py [--json OUT] [--md OUT]
Defaults write tools/clip-speeds.json next to this script and print a
Markdown table on stdout.

Deterministic: fixed 240 Hz sampling, no randomness, no wall-clock use.
"""

import argparse
import bisect
import json
import math
import struct
import sys
from pathlib import Path

SAMPLE_HZ = 240.0

UAL1 = Path(__file__).resolve().parent.parent / "assets" / "characters" / \
    "character-ual-standard.glb"
UAL2 = Path(__file__).resolve().parent.parent / "assets" / "characters" / \
    "character-ual2-standard.glb"

HIPS_NAME = "pelvis"
LEFT_FOOT_NAME = "foot_l"
RIGHT_FOOT_NAME = "foot_r"

# ---------------------------------------------------------------- GLB parsing

_COMP_FMT = {5120: "b", 5121: "B", 5122: "h", 5123: "H", 5125: "I", 5126: "f"}
_NCOMP = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def load_glb(path):
    data = Path(path).read_bytes()
    magic, _ver, _length = struct.unpack_from("<III", data, 0)
    if magic != 0x46546C67:
        raise ValueError(f"{path}: not a GLB file (bad magic {magic:#x})")
    clen, ctype = struct.unpack_from("<II", data, 12)
    if ctype != 0x4E4F534A:
        raise ValueError(f"{path}: first chunk is not JSON")
    gltf = json.loads(data[20:20 + clen])
    off = 20 + clen
    blen, btype = struct.unpack_from("<II", data, off)
    if btype != 0x004E4942:
        raise ValueError(f"{path}: second chunk is not BIN")
    binchunk = data[off + 8:off + 8 + blen]
    return gltf, binchunk


def read_accessor(gltf, binchunk, idx):
    """Return a list of tuples for accessor idx."""
    acc = gltf["accessors"][idx]
    bv = gltf["bufferViews"][acc["bufferView"]]
    fmt_char = _COMP_FMT[acc["componentType"]]
    ncomp = _NCOMP[acc["type"]]
    size = struct.calcsize(fmt_char)
    stride = bv.get("byteStride", ncomp * size)
    base = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    out = []
    for i in range(acc["count"]):
        vals = struct.unpack_from("<%d%s" % (ncomp, fmt_char),
                                   binchunk, base + i * stride)
        out.append(vals)
    return out


# ---------------------------------------------------------------- transforms

def quat_to_mat(q):
    x, y, z, w = q
    n = math.sqrt(x * x + y * y + z * z + w * w) or 1.0
    x, y, z, w = x / n, y / n, z / n, w / n
    xx, yy, zz = x * x, y * y, z * z
    xy, xz, yz = x * y, x * z, y * z
    wx, wy, wz = w * x, w * y, w * z
    return ((1 - 2 * (yy + zz), 2 * (xy - wz), 2 * (xz + wy)),
            (2 * (xy + wz), 1 - 2 * (xx + zz), 2 * (yz - wx)),
            (2 * (xz - wy), 2 * (yz + wx), 1 - 2 * (xx + yy)))


def mat_vec_mul(m, v):
    return (m[0][0] * v[0] + m[0][1] * v[1] + m[0][2] * v[2],
            m[1][0] * v[0] + m[1][1] * v[1] + m[1][2] * v[2],
            m[2][0] * v[0] + m[2][1] * v[1] + m[2][2] * v[2])


def mat_mul(a, b):
    return tuple(tuple(sum(a[i][k] * b[k][j] for k in range(3))
                       for j in range(3)) for i in range(3))


IDENTITY_MAT = ((1.0, 0.0, 0.0), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0))
IDENTITY_QUAT = (0.0, 0.0, 0.0, 1.0)


def _interp_scalar_track(times, values, t):
    """Linear interpolation of a VEC3/VEC4 track at time t."""
    if t <= times[0][0]:
        return values[0]
    if t >= times[-1][0]:
        return values[-1]
    i = bisect.bisect_right(times, (t,)) - 1
    t0, t1 = times[i][0], times[i + 1][0]
    f = 0.0 if t1 == t0 else (t - t0) / (t1 - t0)
    a, b = values[i], values[i + 1]
    return tuple(a[k] + (b[k] - a[k]) * f for k in range(len(a)))


def _interp_quat_track(times, values, t):
    """Nlerp of a quaternion track at time t.

    Consecutive keys in these Mixamo exports flip hemisphere (q and -q
    are the same rotation; LeftUpLeg's x component spans -0.999..0.999),
    so the sign MUST be corrected per interval against the left key --
    lerping across a flip collapses the rotation toward zero and the legs
    hang straight down. (An earlier version flipped against values[0]
    only, which does not fix per-interval flips.)
    """
    if t <= times[0][0]:
        q = values[0]
    elif t >= times[-1][0]:
        q = values[-1]
    else:
        i = bisect.bisect_right(times, (t,)) - 1
        t0, t1 = times[i][0], times[i + 1][0]
        f = 0.0 if t1 == t0 else (t - t0) / (t1 - t0)
        a, b = values[i], values[i + 1]
        if sum(x * y for x, y in zip(a, b)) < 0:
            b = tuple(-c for c in b)
        q = tuple(a[k] + (b[k] - a[k]) * f for k in range(4))
    n = math.sqrt(sum(c * c for c in q)) or 1.0
    return tuple(c / n for c in q)


class ClipSampler:
    """Samples global transforms of Hips / LeftFoot / RightFoot for one clip."""

    def __init__(self, gltf, binchunk, anim):
        self.gltf = gltf
        self.bin = binchunk
        nodes = gltf["nodes"]
        self.parent = {}
        for i, n in enumerate(nodes):
            for c in n.get("children", []):
                self.parent[c] = i
        self.node_index = {}
        for i, n in enumerate(nodes):
            if n.get("name") in (HIPS_NAME, LEFT_FOOT_NAME, RIGHT_FOOT_NAME):
                self.node_index[n["name"]] = i
        # chain (root -> node) for each tracked node
        self.chains = {}
        for name, idx in self.node_index.items():
            chain = []
            cur = idx
            while True:
                chain.append(cur)
                if cur not in self.parent:
                    break
                cur = self.parent[cur]
            self.chains[name] = list(reversed(chain))
        # Foot positions depend on the animated rotations of the WHOLE leg
        # chain (UpLeg, Leg), not just the foot node itself -- load tracks
        # for every node in any chain.
        chain_nodes = set()
        for chain in self.chains.values():
            chain_nodes.update(chain)
        # node index -> {path: (times, values)}
        self.tracks = {}
        duration = 0.0
        for ch in anim["channels"]:
            node = ch["target"]["node"]
            if node not in chain_nodes:
                continue
            samp = anim["samplers"][ch["sampler"]]
            times = read_accessor(gltf, binchunk, samp["input"])
            values = read_accessor(gltf, binchunk, samp["output"])
            duration = max(duration, times[-1][0])
            self.tracks.setdefault(node, {})[ch["target"]["path"]] = (times, values)
        self.duration = duration

    def _local_trs(self, node_idx, t):
        node = self.gltf["nodes"][node_idx]
        tr = self.tracks.get(node_idx, {})
        if "translation" in tr:
            times, vals = tr["translation"]
            trans = _interp_scalar_track(times, vals, t)
        else:
            trans = tuple(node.get("translation", (0.0, 0.0, 0.0)))
        if "rotation" in tr:
            times, vals = tr["rotation"]
            rot = _interp_quat_track(times, vals, t)
        else:
            rot = tuple(node.get("rotation", IDENTITY_QUAT))
        if "scale" in tr:
            times, vals = tr["scale"]
            scale = _interp_scalar_track(times, vals, t)
        else:
            scale = tuple(node.get("scale", (1.0, 1.0, 1.0)))
        return trans, rot, scale

    def global_pos(self, name, t):
        """Global position of a named node at time t (Y-up world)."""
        rot = IDENTITY_MAT
        pos = (0.0, 0.0, 0.0)
        for node_idx in self.chains[name]:
            trans, quat, scale = self._local_trs(node_idx, t)
            # local rotation * scale applied to translation is identity for
            # our rigs (scale ~1), but apply scale to translation anyway.
            scaled = (trans[0] * scale[0], trans[1] * scale[1],
                      trans[2] * scale[2])
            local_rot = quat_to_mat(quat)
            pos = tuple(pos[k] + sum(rot[k][j] * scaled[j] for j in range(3))
                        for k in range(3))
            rot = mat_mul(rot, local_rot)
        return pos


# ---------------------------------------------------------------- signal utils

def _circular_extrema(sig, want_max, min_sep_s, dt, thresh_frac=0.0):
    """Indices of local extrema of a LOOPED signal (period = whole clip).

    Neighbours wrap around, so an extremum sitting on the t=0/duration
    boundary is counted exactly once. Detection is PLATEAU-AWARE: a
    maximal run of (near-)equal samples is one candidate, and it counts
    only if the samples just outside the run are strictly lower (maxima)
    or higher (minima) on BOTH sides. Without this, a flat hold at the
    loop point (first/last keys equal) is counted as a phantom peak:
    the sample at t=0 is >= its wrapped predecessor and == its successor
    while the signal actually keeps rising after the hold (crouch_walk
    and strafe both tripped this). Candidates must clear the mid-range
    threshold, then survive a greedy minimum-separation filter
    (strongest first), which collapses a broad smooth top into one event.
    """
    n = len(sig)
    if n < 5:
        return []
    lo, hi = min(sig), max(sig)
    if hi - lo < 1e-9:
        return []
    mid = (lo + hi) / 2.0
    eps = 1e-9
    min_sep = max(1, int(round(min_sep_s / dt)))
    # Find maximal runs of near-equal values (circular). A run that wraps
    # the boundary is handled by rotating the array so the run starts at 0.
    # Simpler: work on a doubled array and map back.
    ext = sig + sig
    # locate runs in ext covering indices [0, n)
    cand = []  # (center_index, value)
    i = 0
    seen = set()
    while i < n:
        j = i
        while j + 1 < i + n and abs(ext[j + 1] - ext[i]) <= eps:
            j += 1
        # run ext[i..j] has constant value ext[i]
        v = ext[i]
        prev_v = ext[i - 1] if i > 0 else ext[n - 1]
        next_v = ext[j + 1]
        if want_max:
            ok = v >= mid and prev_v < v - eps and next_v < v - eps
        else:
            ok = v <= mid and prev_v > v + eps and next_v > v + eps
        if ok:
            center = (i + j) // 2 % n
            if center not in seen:
                seen.add(center)
                cand.append((center, v))
        i = j + 1
    # Greedy min-separation, strongest first (circular distance).
    order = sorted(range(len(cand)),
                   key=lambda k: cand[k][1] if want_max else -cand[k][1],
                   reverse=True)
    kept = []
    for k in order:
        ci = cand[k][0]
        if all(min(abs(ci - j), n - abs(ci - j)) >= min_sep for j in kept):
            kept.append(ci)
    kept.sort()
    return kept


def find_peaks_wrapped(sig, times, min_sep_s=0.2):
    dt = times[1] - times[0] if len(times) > 1 else 1.0 / SAMPLE_HZ
    return _circular_extrema(sig, True, min_sep_s, dt)


def find_minima_wrapped(sig, times, min_sep_s=0.2):
    dt = times[1] - times[0] if len(times) > 1 else 1.0 / SAMPLE_HZ
    return _circular_extrema(sig, False, min_sep_s, dt)


def principal_axis_2d(points):
    """Dominant eigenvector of the 2x2 covariance of (x, z) points."""
    n = len(points)
    mx = sum(p[0] for p in points) / n
    mz = sum(p[1] for p in points) / n
    sxx = sum((p[0] - mx) ** 2 for p in points) / n
    szz = sum((p[1] - mz) ** 2 for p in points) / n
    sxz = sum((p[0] - mx) * (p[1] - mz) for p in points) / n
    # Eigenvector of [[sxx, sxz], [sxz, szz]] for the larger eigenvalue.
    theta = 0.5 * math.atan2(2 * sxz, sxx - szz)
    # theta gives the major axis only up to the eigenvalue choice; pick the
    # axis with the larger variance explicitly.
    ax1 = (math.cos(theta), math.sin(theta))
    ax2 = (-math.sin(theta), math.cos(theta))
    var1 = sxx * ax1[0] ** 2 + 2 * sxz * ax1[0] * ax1[1] + szz * ax1[1] ** 2
    var2 = sxx * ax2[0] ** 2 + 2 * sxz * ax2[0] * ax2[1] + szz * ax2[1] ** 2
    axis = ax1 if var1 >= var2 else ax2
    major_var = max(var1, var2)
    total = sxx + szz
    return axis, (major_var / total if total > 0 else 0.0)


# ---------------------------------------------------------------- measurement

def measure_clip(gltf, binchunk, anim):
    name = anim.get("name", "?")
    sampler = ClipSampler(gltf, binchunk, anim)
    dur = sampler.duration
    result = {"clip": name, "duration": dur,
              "has_hips_track": HIPS_NAME in sampler.node_index and
              sampler.chains.get(HIPS_NAME) is not None,
              "has_left_foot": LEFT_FOOT_NAME in sampler.node_index,
              "has_right_foot": RIGHT_FOOT_NAME in sampler.node_index}
    if dur <= 0:
        result["error"] = "no keyframe times (duration 0)"
        return result
    # Sample WITHOUT the t=duration endpoint: t=0 and t=duration are the
    # same pose in a looping clip, so including both duplicates one sample
    # and breaks the circular (wrapped) peak detection -- the duplicated
    # plateau edge at the wrap was counted as a phantom strike.
    n = max(8, int(round(dur * SAMPLE_HZ)))
    times = [i / SAMPLE_HZ for i in range(n)]
    hips = [sampler.global_pos(HIPS_NAME, t) for t in times]
    lf = [sampler.global_pos(LEFT_FOOT_NAME, t) for t in times]
    rf = [sampler.global_pos(RIGHT_FOOT_NAME, t) for t in times]

    # --- Hips method (root motion cross-check): true endpoints t=0, t=dur
    h0 = sampler.global_pos(HIPS_NAME, 0.0)
    h1 = sampler.global_pos(HIPS_NAME, dur)
    dx = h1[0] - h0[0]
    dz = h1[2] - h0[2]
    net = math.hypot(dx, dz)
    result["hips_net_disp"] = net
    result["hips_speed"] = net / dur
    hips_y = [p[1] for p in hips]
    result["hips_y_range"] = max(hips_y) - min(hips_y)
    result["hips_y_min"] = min(hips_y)
    result["hips_y_max"] = max(hips_y)

    # --- Foot-relative signals ---
    rel_l = [(lf[i][0] - hips[i][0], lf[i][2] - hips[i][2]) for i in range(n)]
    rel_r = [(rf[i][0] - hips[i][0], rf[i][2] - hips[i][2]) for i in range(n)]
    axis, axis_share = principal_axis_2d(rel_l + rel_r)
    result["travel_axis"] = {"x": axis[0], "z": axis[1],
                             "variance_share": axis_share}
    # Axis label: |z| dominant -> fore-aft (character faces +Z in glTF);
    # |x| dominant -> lateral.
    result["travel_direction"] = ("fore-aft" if abs(axis[1]) >= abs(axis[0])
                                  else "lateral")
    proj_l = [p[0] * axis[0] + p[1] * axis[1] for p in rel_l]
    proj_r = [p[0] * axis[0] + p[1] * axis[1] for p in rel_r]
    range_l = max(proj_l) - min(proj_l)
    range_r = max(proj_r) - min(proj_r)
    result["stride_range_left"] = range_l
    result["stride_range_right"] = range_r
    result["stride_range"] = (range_l + range_r) / 2.0

    foot_y_l = [p[1] for p in lf]
    foot_y_r = [p[1] for p in rf]
    result["foot_y_range_left"] = max(foot_y_l) - min(foot_y_l)
    result["foot_y_range_right"] = max(foot_y_r) - min(foot_y_r)

    # --- Strikes = peaks of the projected foot-hips signal (foot plants
    #     at its maximum forward offset). One peak per step of that foot.
    peaks_l = find_peaks_wrapped(proj_l, times)
    peaks_r = find_peaks_wrapped(proj_r, times)
    n_peaks = len(peaks_l) + len(peaks_r)
    cadence_peaks = n_peaks / dur if dur > 0 else 0.0
    result["peaks_left"] = len(peaks_l)
    result["peaks_right"] = len(peaks_r)
    result["cadence_peaks"] = cadence_peaks

    # --- Cadence cross-check 1: hips vertical-bob minima (one bob/step).
    # Min separation 0.12 s: the fastest clip (full16 sprint, 0.367 s
    # cycle) has bobs 0.18 s apart, and a 0.2 s separation merges them.
    bob_idx = find_minima_wrapped(hips_y, times, min_sep_s=0.12)
    cadence_bob = len(bob_idx) / dur if dur > 0 else 0.0
    result["bob_count"] = len(bob_idx)
    result["cadence_bob"] = cadence_bob

    # --- Cadence cross-check 2: mean-crossings of the difference signal
    # d(t) = projL - projR. d swings once per gait cycle (L ahead -> R
    # ahead -> L ahead), so each mean-crossing is one step. Large
    # amplitude and smooth, so it stays reliable where the hips bob is
    # weak (crouch, strafe).
    d_sig = [proj_l[i] - proj_r[i] for i in range(n)]
    d_mean = sum(d_sig) / n
    crossings = 0
    for i in range(n):
        a = d_sig[i] - d_mean
        b = d_sig[(i + 1) % n] - d_mean
        if (a < 0 <= b) or (b < 0 <= a):
            crossings += 1
    cadence_cross = crossings / dur if dur > 0 else 0.0
    result["cross_count"] = crossings
    result["cadence_cross"] = cadence_cross

    # --- Step length = feet separation at each strike instant ---
    seps = []
    for i in peaks_l:
        seps.append(proj_l[i] - proj_r[i])
    for i in peaks_r:
        seps.append(proj_r[i] - proj_l[i])
    result["step_length"] = (sum(seps) / len(seps)) if seps else 0.0
    result["n_strike_seps"] = len(seps)

    # --- Implied speeds ---
    result["speed"] = result["step_length"] * cadence_peaks
    # Secondary: full swing range x cadence (overestimates: the planted
    # foot keeps travelling backward past the next strike until toe-off).
    result["speed_range"] = result["stride_range"] * cadence_peaks
    result["speed_bob"] = result["step_length"] * cadence_bob
    # Agreement flags. Primary cross-check is peaks vs d-crossings (both
    # derived from the foot signals); bob is secondary because the vertical
    # bob is weak/shallow in crouch and strafe clips. Flags are only
    # meaningful for locomotion clips -- idle sway and one-shot actions
    # (climb, slide, jump) have no step cycle, so their estimators are
    # noise and are not flagged.
    result["is_locomotion"] = (result["speed"] > 0.3 and
                               result["step_length"] > 0.1 and
                               cadence_peaks > 0.5)

    def _rel_diff(a, b):
        if a <= 1e-6 or b <= 1e-6:
            return 0.0 if (a <= 1e-6 and b <= 1e-6) else 1.0
        return abs(a - b) / max(a, b)

    d_cross = _rel_diff(cadence_peaks, cadence_cross)
    d_bob = _rel_diff(cadence_peaks, cadence_bob)
    result["cadence_disagree"] = bool(
        result["is_locomotion"] and (d_cross > 0.15 or d_bob > 0.15))
    result["cadence_disagree_pct"] = 100.0 * max(d_cross, d_bob)
    result["cadence_cross_disagree_pct"] = 100.0 * d_cross
    result["cadence_bob_disagree_pct"] = 100.0 * d_bob
    if result["step_length"] > 1e-6 and result["stride_range"] > 1e-6:
        d = (result["stride_range"] - result["step_length"]) / \
            result["step_length"]
        result["range_over_step_pct"] = 100.0 * d
        result["stride_method_disagree"] = bool(
            result["is_locomotion"] and d > 0.25)
    else:
        result["range_over_step_pct"] = 0.0
        result["stride_method_disagree"] = False
    return result


def md5_of(path):
    import hashlib
    return hashlib.md5(Path(path).read_bytes()).hexdigest()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--json", default=None)
    ap.add_argument("--md", default=None)
    args = ap.parse_args()

    files = [("character-ual-standard.glb", UAL1),
             ("character-ual2-standard.glb", UAL2)]
    all_results = []
    for label, path in files:
        if not path.exists():
            print(f"MISSING FILE: {path}", file=sys.stderr)
            continue
        gltf, binchunk = load_glb(path)
        print(f"# {label}  md5={md5_of(path)}  clips={len(gltf['animations'])}",
              file=sys.stderr)
        for anim in gltf["animations"]:
            r = measure_clip(gltf, binchunk, anim)
            r["source"] = label
            all_results.append(r)
            print(f"  {r['clip']:<22} dur={r['duration']:6.3f}s "
                  f"hips_speed={r.get('hips_speed', float('nan')):5.3f} "
                  f"step={r.get('step_length', float('nan')):5.3f}m "
                  f"cad={r.get('cadence_peaks', float('nan')):5.2f}/s "
                  f"(bob {r.get('cadence_bob', float('nan')):5.2f}, "
                  f"x {r.get('cadence_cross', float('nan')):5.2f}) "
                  f"speed={r.get('speed', float('nan')):5.3f} m/s "
                  f"{'LOCO' if r.get('is_locomotion') else '-'}",
                  file=sys.stderr)

    if args.json:
        Path(args.json).write_text(json.dumps(all_results, indent=2) + "\n")
        print(f"wrote {args.json}", file=sys.stderr)

    lines = []
    lines.append("| clip | source | dur (s) | hips speed (m/s) | step length "
                 "(m) | swing range (m) | cadence peaks/s | cadence bob/s | "
                 "cadence cross/s | implied speed (m/s) | speed via range (m/s) | flags |")
    lines.append("|---|---|---|---|---|---|---|---|---|---|---|---|")
    for r in all_results:
        flags = []
        if r.get("stride_method_disagree"):
            flags.append(f"RANGE-OVER-STEP {r['range_over_step_pct']:.0f}%")
        if r.get("cadence_disagree"):
            flags.append(
                f"CADENCE-DISAGREE cross {r['cadence_cross_disagree_pct']:.0f}%"
                f" / bob {r['cadence_bob_disagree_pct']:.0f}%")
        if not r.get("is_locomotion") and r.get("speed", 0) > 0.05:
            flags.append("weak/no locomotion")
        if not r.get("has_hips_track"):
            flags.append("NO HIPS TRACK")
        if not r.get("has_left_foot") or not r.get("has_right_foot"):
            flags.append("NO FOOT TRACK")
        src = "ual1" if "ual-standard" in r["source"] else "ual2"
        lines.append(
            f"| {r['clip']} | {src} | {r['duration']:.3f} | "
            f"{r.get('hips_speed', float('nan')):.3f} | "
            f"{r.get('step_length', float('nan')):.3f} | "
            f"{r.get('stride_range', float('nan')):.3f} | "
            f"{r.get('cadence_peaks', float('nan')):.2f} | "
            f"{r.get('cadence_bob', float('nan')):.2f} | "
            f"{r.get('cadence_cross', float('nan')):.2f} | "
            f"{r.get('speed', float('nan')):.3f} | "
            f"{r.get('speed_range', float('nan')):.3f} | {'; '.join(flags)} |")
    md = "\n".join(lines) + "\n"
    if args.md:
        Path(args.md).write_text(md)
        print(f"wrote {args.md}", file=sys.stderr)
    else:
        print(md)


if __name__ == "__main__":
    main()
