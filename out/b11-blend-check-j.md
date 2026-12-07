# Stream J — Blend-fix frame check (BUILD 11 re-render)

Re-render of `out/build11-blended-showcase.mp4` after the Stream J blend fixes
(commits: engine `scripts/blend_engine.gd` + `scripts/character_animation.gd`,
reel `out/b11_blended_reel.gd`, tests `test/test_blend_fix_j.gd`).
Method: Stream I's exactly (`out/b11-blend-diagnosis/measure.py` /
`analyze2.py`, masked frame-to-frame MAD at full 20 fps, same verdict scale
vs steady-loco baseline). Scripts adapted in `out/b11-blend-check-j/`
(`measure_j.py` — also measures ALL rendered frames, not just the nominal
schedule — and generates the float-accumulation schedule sim I built by hand;
`analyze_j.py` is `analyze2.py` with the OUT path changed; `bbox_j.py` is the
yellow-shirt character-bbox track). New baseline steady-loco median **3.33**
(I: 3.24).

## Result

- **1916 frames, 95.8 s** (was 1846 / 92.3 s; +70 frames from the five OMNI
  turn segments lengthened 0.6 → 1.3 s). MP4 MD5
  `b80278b1dff37e5da0538a63e6291cf8`, 7,837,325 bytes, 1280×720 H.264 20 fps.
- **ffmpeg scdet > 0.10: ZERO scene cuts** (old MP4 had 2: the black first
  frame at 0.05 s and the box vanish at 44.70 s — both gone).
- **Frame 1 is a real frame** (mean brightness 206, was blank black).
- GUT: **50/50, 270 asserts** (`test/junit-blend-fix-j.xml`).

## Per-defect before → after (join peak / event peak, masked MAD)

| Defect | Before (I) | After (J) | Verdict |
|---|---|---|---|
| 44.70 s box vanish | 29.57 ×9.1 SNAP | 8.54 ×2.6 elevated | FIXED — box stays visible in frames 894/896/899; the 8.54 is the jump-land + camera slew back from the side view, not a vanish |
| 45.70 s prone entry | 14.45 ×4.5 POP | entry event 4.61 ×1.4 smooth | FIXED — settle + 0.35 s xfade; the fall itself still reads 13–14.5 at 47.15–47.25 s (3 sustained frames, body intact in frames 943/945: a fast continuous drop, not a pop) |
| 48.25 s prone→stand melt | event 8.02 ×2.5; bbox h 81→40, area dip 357 | event 1.04 ×0.3 smooth | FIXED — clip-played get-up; bbox height rises gradually 46→134, area stays 900–1300, no dip |
| 53.45 s knockback | event 10.96 ×3.4 | join 3.00 ×0.9 smooth, event 5.58 ×1.7 | FIXED — FADE_IN_HEAVY 0.17 s; frame 1070 upright at fire, 1075 fully knocked back: a hard hit spread over 5 frames, not a 1-frame snap |
| 54.95 s death | 10.08 ×3.1 | join 4.30 ×1.3 smooth, event 7.74 ×2.3 | FIXED (melt was only on the respawn side; death fall itself unchanged — same clip, bbox track old≈new) |
| 57.15 s respawn melt | event 9.11 ×2.8; area dip 459 | join 3.33 ×1.0 smooth | FIXED — clip-played get-up (Respawn state, AUTO+AT_END); no area dip (min 955). Bbox height dips 141→48 over 3 frames at the Dead→Respawn xfade: frames 1143/1146 show the lying body intact, just rolled edge-on to the low camera — a pose change between two lying clips, not a squash. Get-up mid-clip still runs fast (14–19 at 57.75–58.00 s, 6 sustained frames; frames 1157/1160 show a continuous rise, camera pulling back) |
| OMNI yaw leak (65.6–88.8 s) | seg 36 opened with a 167° U-turn + 1.16 s camera chase | seg 36 join 3.57 ×1.1 smooth | FIXED — yaw reset per segment; no stale-yaw U-turn at the OMNI opening |
| First frame black | pair-1 MAD 209.16 | real frame | FIXED — warm-up call |

## What is NOT fixed (stated plainly)

- The OMNI 360 FLOW cuts still flag POP on the MAD scale (seg 45 turn
  15.06 ×4.5, seg 46 join 13.47 ×4.0, seg 48 slide entry 13.38 ×4.0, seg 50
  CUT FORWARD 13.56–15.81 ×4.1–4.7), HIGHER than I's 7–9 for the same
  segments. Cause: the turns now actually happen as designed (full 90°/180°
  swings at sprint with a following camera) instead of being smeared and
  incomplete under the leaked yaw. Frames 1656/1665/1673 and 1824/1827 show
  coherent intermediate angles — a fast continuous pan/cut, not a
  discontinuity — but the per-frame deltas are the highest left in the reel.
  Lowering them would mean longer turn segments or a slower yaw rate, not a
  blend fix.
- The lying↔standing CLIPS themselves are fast: the prone-entry fall
  (~0.75 s body drop), the death fall (~1 s), and the respawn get-up all
  move the body through the frame quickly. That is the UAL clips' own motion,
  same as the game plays — the melt/squash is gone, the speed is not.
- Melee/roll entries left at 0.08 s (peaks 5.25/5.27, smooth) per the brief.
- The respawn segment is 1.5 s but LayToIdle is 1.53 s, so the AT_END switch
  lands ~0.03 s into the following RUN segment (character finishes standing
  as the run starts).
- The game still has no knockback OneShot — FADE_IN_HEAVY is wired only in
  the reel until a hit-reaction OneShot lands in the game.
