#!/usr/bin/env python3
"""Warzone-trait audio remix (Patrick 2026-12-22, clean-room).

Re-mixes the repo's own CC0 composites (sources read from a fixed
git revision, default a109867 = flagship+hit-sounds state) toward
the documented Warzone/CoD traits, with EQ / envelope / trim and
original seeded synth crack layers only. No Warzone audio is
downloaded or copied; traits are the published mechanism:
short dry high hit tick, armour crack = sharp transient, flesh =
low thud, head = brighter/shorter snap, plate break = instant
crack + crackle, gun = crack (<5 ms HF transient) + body + mech
+ controlled tail, no reverb wash on the tick.

Measured gaps fixed (before, spectral analysis 2026-12-22):
- tick 87 ms, 90% energy >6 kHz (icepick, no click body)
- body/head 297/257 ms, -20 dB decay 247/196 ms (wash on strings)
- armour take A centroid 897 Hz, 68% sub (thump, not crack);
  take B 1956 Hz (takes inconsistent)
- plate break peak at 14.5 ms, centroid 844 Hz, 2% air (dull,
  late) in a 547 ms file
- guns: 3.5-5 ms head silence, peak 21-250 ms late, first-30 ms
  centroid 431 Hz (AK) / 467 Hz (pump) = no crack up front,
  0.76-1.39 s tails (pump 66% energy after 300 ms, LMG/pump
  66-75% air hiss); far guns 1.1-1.7 s, peaks -3.4..-9 dB

Usage: python3 tools/remix_wz_audio.py [--rev a109867]
Writes audio/*.ogg in place (mono 44.1 kHz Vorbis q5).
"""
import argparse
import subprocess
import sys

import numpy as np

SR = 44100
REV = "a109867"


def load_git(path: str) -> np.ndarray:
    blob = subprocess.check_output(["git", "show", f"{REV}:{path}"])
    raw = subprocess.check_output(
        ["ffmpeg", "-v", "error", "-i", "pipe:0", "-ac", "1",
         "-ar", str(SR), "-f", "f32le", "-"], input=blob)
    return np.frombuffer(raw, dtype=np.float32).astype(np.float64)


def save(path: str, x: np.ndarray) -> None:
    pcm = (np.clip(x, -1, 1) * 32767).astype("<i2").tobytes()
    subprocess.run(
        ["ffmpeg", "-v", "error", "-y", "-f", "s16le", "-ar", str(SR),
         "-ac", "1", "-i", "pipe:0", "-c:a", "libvorbis", "-q:a", "5",
         path], input=pcm, check=True)


def eq(x, points):
    """Zero-phase magnitude EQ. points: [(freq, gain_db), ...]
    log-frequency interpolated, flat outside the ends."""
    n = len(x)
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1 / SR)
    pf = np.array([p[0] for p in points], dtype=float)
    pg = np.array([p[1] for p in points], dtype=float)
    gain_db = np.interp(np.log10(np.maximum(f, 1.0)),
                        np.log10(pf), pg)
    return np.fft.irfft(spec * 10 ** (gain_db / 20), n)


def trim_head(x, thresh_db=-45.0, keep_ms=0.3):
    peak = np.max(np.abs(x)) + 1e-12
    idx = np.where(np.abs(x) > peak * 10 ** (thresh_db / 20))[0]
    if len(idx) == 0:
        return x
    start = max(0, idx[0] - int(keep_ms / 1000 * SR))
    return x[start:]


def fit(x, dur_ms, fade_ms=12.0):
    n = int(dur_ms / 1000 * SR)
    x = x[:n].copy()
    if len(x) < n:
        x = np.pad(x, (0, n - len(x)))
    f = int(fade_ms / 1000 * SR)
    if f > 0:
        x[-f:] *= np.linspace(1, 0, f) ** 1.5
    # 0.4 ms attack ramp kills codec-edge clicks, keeps transient.
    a = int(0.0004 * SR)
    x[:a] *= np.linspace(0.2, 1, a)
    return x


def decay_after(x, start_ms, end_gain):
    """Extra exponential decay from start_ms to end_gain at file end."""
    n = len(x)
    t = np.arange(n) / SR * 1000
    span = max(n / SR * 1000 - start_ms, 1.0)
    g = np.ones(n)
    m = t > start_ms
    g[m] = np.exp(np.log(end_gain) * (t[m] - start_ms) / span)
    return x * g


def tail_taper(x, knee_ms, mid_ms, mid_gain, end_gain):
    t = np.arange(len(x)) / SR * 1000
    g = np.interp(t, [0, knee_ms, mid_ms, t[-1]],
                  [1.0, 1.0, mid_gain, end_gain])
    return x * g


def attack_boost(x, gain=1.45):
    """Transient shaping: lift first 25 ms, unity by 70 ms, so
    the crack/body peak lands up front, not on late mech/tail."""
    t = np.arange(len(x)) / SR * 1000
    g = np.interp(t, [0, 25, 70, t[-1]], [gain, gain, 1.0, 1.0])
    return x * g


def crack(n_ms, seed, hp_hz=1800.0, decay=260.0):
    """Original synth crack: high-passed noise, fast decay."""
    rng = np.random.default_rng(seed)
    n = int(n_ms / 1000 * SR)
    noise = rng.uniform(-1, 1, n)
    # One-pole high-pass.
    alpha = 1.0 / (1.0 + 2 * np.pi * hp_hz / SR)
    y = np.zeros(n)
    prev_x = prev_y = 0.0
    for i in range(n):
        prev_y = alpha * (prev_y + noise[i] - prev_x)
        prev_x = noise[i]
        y[i] = prev_y
    t = np.arange(n) / SR
    y *= np.exp(-t * decay)
    return y / (np.max(np.abs(y)) + 1e-12)


def possh(dur_ms, seed, bright=1.0):
    """Original wet flesh 'possh': band-swept noise splat with
    squelch wobble + pitch-drop thump + droplet grains. Patrick
    2026-12-22 correction: hit = wet possh, NOT a tick click."""
    rng = np.random.default_rng(seed)
    n = int(dur_ms / 1000 * SR)
    t = np.arange(n) / SR
    noise = rng.uniform(-1, 1, n)
    # Two cascaded one-pole low-passes, cutoff sweeping down:
    # the splat opens bright and closes wet/dark.
    y = np.zeros(n); lp1 = lp2 = 0.0
    for i in range(n):
        fc = (2800 * bright) * np.exp(-t[i] * 14) + 650
        a = 1 - np.exp(-2 * np.pi * fc / SR)
        lp1 += a * (noise[i] - lp1)
        lp2 += a * (lp1 - lp2)
        y[i] = lp2
    # High-pass ~160 Hz (one-pole) so it stays low-mid, not sub.
    hp = np.zeros(n); prev_x = prev_y = 0.0
    alpha = 1.0 / (1.0 + 2 * np.pi * 160 / SR)
    for i in range(n):
        prev_y = alpha * (prev_y + y[i] - prev_x)
        prev_x = y[i]; hp[i] = prev_y
    env = (1 - np.exp(-t * 700)) * np.exp(-t * 26)
    wobble = 1 + 0.35 * np.sin(2 * np.pi * 85 * t) * np.exp(-t * 30)
    splat = hp * env * wobble
    # Pitch-drop thump 150 -> 65 Hz.
    phase = np.cumsum(2 * np.pi * (65 + 85 * np.exp(-t * 40)) / SR)
    thump = np.sin(phase) * np.exp(-t * 34) * 0.55
    # Wet droplet grains.
    drops = np.zeros(n)
    for k in range(7):
        at = rng.uniform(0.015, dur_ms / 1000 * 0.55)
        f0 = rng.uniform(600, 1100) * bright
        i0 = int(at * SR); m = min(n - i0, int(0.03 * SR))
        if m <= 0: continue
        tt = np.arange(m) / SR
        drops[i0:i0+m] += (np.sin(2*np.pi*(f0*np.exp(-tt*45))*tt)
                           * np.exp(-tt*160) * rng.uniform(0.05, 0.16))
    out = splat * 2.6 + thump + drops
    return out / (np.max(np.abs(out)) + 1e-12)


def add_at(x, layer, at_ms, gain_db):
    i = int(at_ms / 1000 * SR)
    j = min(len(x), i + len(layer))
    if j > i:
        x[i:j] += layer[:j - i] * 10 ** (gain_db / 20)
    return x


def normalize(x, peak_db):
    peak = np.max(np.abs(x)) + 1e-12
    return x * (10 ** (peak_db / 20) / peak)


def process(name, fn, peak_db=-2.0, alias_of=None):
    src = alias_of or name
    x = load_git(f"audio/{src}.ogg")
    x = fn(x)
    x = normalize(x, peak_db)
    save(f"audio/{name}.ogg", x)
    print(f"{name}: {len(x)/SR*1000:.0f} ms peak {peak_db} dB")


def main():
    global REV
    ap = argparse.ArgumentParser()
    ap.add_argument("--rev", default=REV)
    REV = ap.parse_args().rev

    # --- Hit tap: mini wet possh, NOT a tick click (Patrick
    # correction). Old click source buried -20 dB under possh. ---
    def hit_tap(x):
        x = fit(eq(trim_head(x), [(300, -6), (1200, -14),
                                  (4000, -24), (10000, -30)]), 75, 12)
        x = x * 10 ** (-20 / 20)
        return add_at(x, possh(75, 4001, bright=1.15), 0, -2)
    process("hit", hit_tap, -3.0)

    # --- Flesh: low thud kept, wash cut (297 -> 210 ms). ---
    def body(x, seed):
        x = fit(decay_after(
            eq(trim_head(x), [(30, -6), (90, 0), (400, 0),
                              (1600, 2.5), (5000, 0), (12000, -4)]),
            60, 0.25), 230)
        return add_at(x, possh(230, seed), 0, -2.5)
    for i, take in enumerate(("a", "b")):
        process(f"hit_body_{take}", lambda x, i=i: body(x, 4010 + i))
    process("hit_body", lambda x: body(x, 4010), alias_of="hit_body_a")

    # --- Head: brighter, shorter snap than flesh (257 -> 175). ---
    def head(x, seed):
        x = fit(decay_after(
            eq(trim_head(x), [(50, -10), (150, -2), (800, 0),
                              (2500, 4), (5500, 4), (12000, -2)]),
            45, 0.20), 195)
        return add_at(x, possh(195, seed, bright=1.35), 0, -7)
    for i, take in enumerate(("a", "b")):
        process(f"hit_head_{take}", lambda x, i=i: head(x, 4020 + i))
    process("hit_head", lambda x: head(x, 4020), alias_of="hit_head_a")

    # --- Armour: kill sub thump, crack transient up front. ---
    for i, take in enumerate(("a", "b")):
        def armour(x, i=i):
            x = eq(trim_head(x), [(60, -20), (170, -8), (450, 2),
                                  (1200, 2), (2800, 4.5), (5500, 3.5),
                                  (11000, 0), (18000, -5)])
            x = decay_after(x, 65, 0.20)
            x = fit(x, 215)
            # Wet possh base muffled behind the plate.
            wet = eq(possh(215, 4030 + i, bright=0.7),
                     [(80, 0), (500, 0), (1500, -10), (5000, -22)])
            x = add_at(x, wet, 0, -10)
            x = add_at(x, crack(16, 4100 + i), 0, -9)
            return x
        process(f"hit_armour_{take}", armour)

    # --- Plate break: instant crack + crackle, 547 -> 360 ms. ---
    def plate(x):
        x = eq(trim_head(x), [(60, -16), (150, -6), (600, 0),
                              (3000, 6), (6500, 5), (13000, 0)])
        x = decay_after(x, 90, 0.16)
        x = fit(x, 360, 20)
        x = add_at(x, crack(20, 4200, decay=200), 0, -6)
        x = add_at(x, crack(14, 4201, decay=300), 52, -14)
        x = add_at(x, crack(10, 4202, decay=380), 118, -20)
        return x
    process("armour_plate_break", plate)

    # --- Guns near: crack + body + mech + controlled tail. ---
    # name: (dur_ms, crack_db, tail_mid_gain, hi_db, air_db)
    guns = {
        "fire_ak47":        (700, -6, 0.42, 4, 0),
        "fire_mp5":         (650, -7, 0.42, 4, 1),
        "fire_smg_bullpup": (650, -7, 0.45, 3, 0),
        "fire_lmg":         (700, -6, 0.42, 0, -14),
        "fire_glock":       (600, -7, 0.50, 1, -12),
        "fire_colt1911":    (600, -7, 0.50, 4, 1),
        "fire_pump_shotgun": (900, -5, 0.55, 0, -14),
        "fire_mag_shotgun": (750, -5, 0.50, 4, 0),
        "fire_semi_shotgun": (750, -5, 0.50, 3, -2),
        "fire_marksman":    (850, -6, 0.58, 4, 1),
        "fire_sniper":      (1000, -5, 0.62, 4, 2),
    }
    for i, (name, (dur, cdb, mid, hi, air)) in enumerate(guns.items()):
        def gun(x, dur=dur, cdb=cdb, mid=mid, hi=hi, air=air, i=i):
            x = eq(trim_head(x), [(35, -8), (90, 0), (500, 0),
                                  (1800, 1.5), (4000, hi),
                                  (7000, air * 0.75), (13000, air)])
            x = fit(x, dur, 25)
            x = tail_taper(x, 100, 300, mid, mid * 0.55)
            x = attack_boost(x)
            x = add_at(x, crack(20, 4300 + i, decay=190), 0, cdb)
            return x
        process(name, gun, peak_db=-1.4)
    # shot.ogg: rebuild from AK source with the AK recipe.
    dur, cdb, mid, hi, air = guns["fire_ak47"]
    def shot(x):
        x = eq(trim_head(x), [(35, -8), (90, 0), (500, 0),
                              (1800, 1.5), (4000, hi),
                              (7000, air * 0.75), (13000, air)])
        x = fit(x, dur, 25)
        x = tail_taper(x, 100, 300, mid, mid * 0.55)
        x = attack_boost(x)
        return add_at(x, crack(20, 4300, decay=190), 0, cdb)
    process("shot", shot, alias_of="fire_ak47")

    # --- Guns far: dull by design; head trim, tail + peak fix. ---
    for name in guns:
        far = name + "_far"
        dur = 1150 if "sniper" in name else 950
        def far_fn(x, dur=dur):
            x = trim_head(x)
            x = fit(x, dur, 40)
            return tail_taper(x, 180, 450, 0.55, 0.30)
        process(far, far_fn, peak_db=-6.0)

    print("done")


if __name__ == "__main__":
    sys.exit(main())
