# Stream C Phase 2 — on-device evidence (Limrun emulator, BUILD 12 APK)

APK: `out/try-hards.apk`, 82,430,969 bytes, MD5 `f073acf1f502e69a3058753a03bca067`
(`tools/build_apk.sh` exit 0; known deviation: minSdk 24, not 26; menu label
still says "BUILD 11" — not bumped for BUILD 12, not Stream C scope).
Emulator: `android_usea_01m98ak4h5fvdagj1wqfem2jwp` ("Try Hards B11
Playtest"). Screenshots 1616x720; videos 808x360 (30 fps). Button true
centres (Phase 1 pixel bbox): SLIDE (1028,119), ADS (1321,266),
FIRE (1321,120), JUMP (1168,120). PLAY (808,259); PLAY AGAIN (808,466).

## What is PROVEN on-device

**Tac sprint — YES, twice over.**
- Run 1 (`d08-slide-run1.mp4`): stick held while pinned against a crate —
  stamina drained the full 3 s pool in ~3 s and the gun raised (wood
  centroid cy 271→243, pixel count 210→450).
- Run 5 (`d17-slide-run5.mp4`, frame f150, t=15.0): gun raised toward the
  crosshair, stamina bar visibly drained from full, knob deflected at
  full stick; gun wood centroid cy 271→248, n 1200→~800. A second raise
  at t=19.2-19.4 (cy 243-244, n~760).
- Run 7 (`d21-slide-run7.mp4`): two more tac raises, t=5.1-5.2 and
  t=9.0-9.3 (cy 267→252-258, n 1200→~700-800).
- Run 8 (`d22-slide-run8.mp4`): three tac raises, t=4.5, t=8.0, t=10.8
  (cy 283→227).

**Slide — NOT captured on-device in 8 recorded runs (~25 slide attempts).**
GUT proves the code fix (139 tests, 627 asserts — see below); the
on-device capture failed on a characterised tooling limit, not on the
game code. See "Why the slide never landed".

## The runs

| Run | File | Scroll | Taps | Outcome |
|-----|------|--------|------|---------|
| 1 | `d08-slide-run1.mp4` (26.0 s) | (360,600) amt 500 | +3 s | Ran ~0.7 s, hit crate ~5 m, pinned; tac drained full pool; tap landed while pinned (speed ~0) — no slide |
| 2 | `d10-slide-run2.mp4` (21.4 s) | (360,600) amt 500 | +1.5 s | Moved ~10 m; tap landed ~t=9.5, ~0.5 s after finger lift — no slide |
| 3 | `d11-slide-run3.mp4` (25.8 s) | (360,600) amt 500 | +0.5 s, +2.0 s | No run at all — scroll touch-down recentred the base to the top-left clamped extreme; no slide |
| 4 | `d16-slide-run4.mp4` (17.7 s) | (700,600) amt 500 | +0.8 s, +1.6 s | **Hold measured ~0.2 s** (knob deflected t=4.0-4.1, rest by t=4.2); taps landed after release — no slide |
| 5 | `d17-slide-run5.mp4` (25.7 s) | (700,600) amt 500 x4 | +0.10/+0.20/+0.30/+0.15 s after scroll | Tac proven (f150 gun raise + stamina drain); taps landed just after holds — no slide |
| 6 | `d18-slide-run6.mp4` (24.7 s) | (700,600) amt 500 x6 | simultaneous with scroll | Player moved in steps; horizon stayed y 160-162, gun cy 222-230 flat — no tac raise, no slide |
| 7 | `d21-slide-run7.mp4` (16.5 s) | (700,600) amt **2000** x2 | +0.4 s, +0.8 s | **Hold ~0.5 s** (amount scales it); two tac raises; taps landed at the hold boundary — no slide |
| 8 | `d22-slide-run8.mp4` (15.4 s) | (700,600) amt **2000** x4 | tap 0.3 s / 0.1 s BEFORE scroll, simultaneous, scroll 0.2 s before tap | Three tac raises (t=4.5, 8.0, 10.8); horizon never rose (no camera drop) — no slide |
| probe | `d20-probe2000.mp4` (8.9 s) | — | — | VOID: match already over ("BOT-4 WINS", YOU 0 kills / 4 deaths); frozen match-end screen |

Scripts: `run-slide1.sh` … `run-slide8.sh`, `run-probe2000.sh` in this
directory. Frame dumps: `run2-frames/`, `run3-frames/`, `run4-frames/`,
`run5-frames/`, `run6-frames/`, `run7-frames/`, `run8-frames/`,
`probe-frames/`.

## Why the slide never landed (tooling limit, measured)

1. **The lim scroll is a fast swipe, not a hold.** Knob deflection lasts
   ~0.2 s at amount 500, ~0.5 s at amount 2000 (run 4: deflected t=4.0-4.1,
   rest by t=4.2; run 7: deflected t=5.0-5.4).
2. **A tap must land inside that hold, at speed > 5.0 m/s.** The slide
   needs `crouch_pressed` while sprinting; the hold is the only sprinting
   window.
3. **lim tap/scroll calls take ~1-3 s to execute, with ±0.5 s variance,**
   so a tap launched after (or even just before) the scroll cannot be
   placed reliably inside a 0.2-0.5 s window. Eight runs tried every
   configuration: tap +0.1…+3.0 s after scroll, simultaneous, tap 0.1-0.3 s
   before scroll, amounts 200/500/2000, scroll x 288/360/700.
4. **The scroll's touch-down point is noisy.** The follow-thumb base
   recentres on the touch; (700,600) lands near (660,570) when the player
   is alive but at the top-left clamped extreme (261,93) in other runs
   (run 3; the (360,600) probe where the player died mid-gesture) — the
   stick then points up-left and the player veers into the west wall.
   Base position resets to default on match start (PLAY AGAIN).

## What would capture it (recommendation, not implemented)

- A human playtest tap (a person holds the stick and taps SLIDE — the
  window is trivially hittable by hand).
- Or a scripted input sequence that holds the stick (e.g. an ADB
  `input swipe` with an explicit duration, or a debug input injector) —
  note the task forbids `adb shell input`, so this needs the Lead's call.
- Or a slide-press buffer in the game (input-systems Pattern 3: 0.15 s
  window, consume once) — the SLIDE tap is currently a one-frame edge
  with no buffer, so a tap 0.1 s late is a miss. This is scope creep
  beyond the two assigned fixes; flagged for the Lead, not implemented.

## GUT (final re-run, 2026-12-07, Godot 4.7.2, `-gdir=res://test`)

- `test_stream_c_tac_slide` **5/5 pass** (27 asserts) —
  `out/b12-stream-c/gut-final-new.log`, `test/junit-stream-c-phase2-final.xml`
- `test_slide` 10/10 (64), `test_movement_build11` 22/22 (80),
  `test_movement_phase2` 13/13 (55), `test_movement_gaps` 22/22 (101),
  `test_viewmodel_states` 15/15 (96), `test_logic` 37/37 (154),
  `test_ui` 15/15 (50) — all exit 0.
- **Total: 139 tests, 627 asserts, all green.**
