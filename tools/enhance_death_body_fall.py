#!/usr/bin/env python3
"""Enhance death_body_fall.ogg with an original body-knock layer.

The in-repo file (CC0 Kenney/qubodup composite, see audio/README.md)
was sub-heavy: 54% of energy below 150 Hz, only 26% in the
150-800 Hz band that reads as a body/gear knock on phone speakers.
This adds a seeded, original synthesized knock (damped 170/255/430 Hz
resonances + 150-800 Hz band-limited noise thump, main hit at the
existing ~6 ms impact peak plus a softer settle knock at 0.30 s),
then peak-normalizes to -1.2 dBFS. No external audio is used; the
unknown-provenance preview file was deliberately NOT imported.

Source is read from a fixed git revision (default b2b0b68, the
pre-enhancement state) so re-runs never stack the layer twice.
Writes audio/death_body_fall.ogg in place (mono 44.1 kHz Vorbis q5)
and prints before/after band energy + peak.
"""
import argparse
import subprocess

import numpy as np

SR = 44100
REV = "b2b0b68"
PATH = "audio/death_body_fall.ogg"


def load_git(rev: str) -> np.ndarray:
    blob = subprocess.check_output(["git", "show", f"{rev}:{PATH}"])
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


def band_shares(x: np.ndarray) -> dict:
    spec = np.abs(np.fft.rfft(x * np.hanning(len(x)))) ** 2
    f = np.fft.rfftfreq(len(x), 1 / SR)
    tot = spec.sum()
    return {f"{lo}-{hi}": 100.0 * spec[(f >= lo) & (f < hi)].sum() / tot
            for lo, hi in [(0, 60), (60, 150), (150, 800),
                           (800, 3000), (3000, 22050)]}


def knock(n: int, start_s: float, gain: float,
          rng: np.random.Generator) -> np.ndarray:
    """One body knock: damped low-mid resonances + band thump."""
    out = np.zeros(n)
    t = np.arange(n) / SR - start_s
    live = t >= 0
    tt = t[live]
    layer = np.zeros_like(tt)
    for freq, amp, decay in [(170.0, 1.0, 28.0), (255.0, 0.7, 36.0),
                             (430.0, 0.45, 55.0), (640.0, 0.22, 80.0)]:
        layer += amp * np.sin(2 * np.pi * freq * tt) * np.exp(-decay * tt)
    # Band-limited (150-800 Hz) seeded noise: gear/cloth thump.
    noise = rng.standard_normal(len(tt))
    spec = np.fft.rfft(noise)
    f = np.fft.rfftfreq(len(tt), 1 / SR)
    spec[(f < 150) | (f > 800)] = 0.0
    thump = np.fft.irfft(spec, len(tt))
    thump /= np.max(np.abs(thump)) + 1e-12
    layer += 0.8 * thump * np.exp(-45.0 * tt)
    # 2 ms attack so the knock lands with the impact, no click.
    attack = np.minimum(1.0, tt / 0.002)
    out[live] = gain * layer * attack
    return out


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rev", default=REV)
    args = ap.parse_args()
    x = load_git(args.rev)
    before = band_shares(x)
    peak_before = float(np.max(np.abs(x)))
    rng = np.random.default_rng(20261222)
    y = x + knock(len(x), 0.004, 0.42, rng) \
        + knock(len(x), 0.30, 0.14, rng)
    # Peak ceiling -1.2 dBFS (headroom for Vorbis overshoot).
    y *= (10 ** (-1.2 / 20.0)) / np.max(np.abs(y))
    save(PATH, y)
    # Measure the written file, not the float mix.
    raw = subprocess.check_output(
        ["ffmpeg", "-v", "error", "-i", PATH, "-ac", "1",
         "-ar", str(SR), "-f", "f32le", "-"])
    z = np.frombuffer(raw, dtype=np.float32).astype(np.float64)
    after = band_shares(z)
    print(f"duration {len(z)/SR:.3f}s")
    print(f"peak {20*np.log10(peak_before):.2f} dBFS -> "
          f"{20*np.log10(np.max(np.abs(z))):.2f} dBFS")
    for band in before:
        print(f"{band} Hz: {before[band]:.1f}% -> {after[band]:.1f}%")


if __name__ == "__main__":
    main()
