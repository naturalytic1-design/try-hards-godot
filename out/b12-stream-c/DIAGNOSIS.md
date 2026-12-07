# Stream C — PHASE 1 DIAGNOSIS (BUILD 11, slide / ADS / tac-sprint in first person) — 2026-12-07

## Verdicts (one line each)
- **ADS: WORKING.** Hold-zoom wiring is complete and the gun visibly centres on a true-centre tap (video frames). The playtest's "never centred or zoomed" is an input artefact: ADS is hold-to-zoom and a tap gives only a ~0.3 s flicker, invisible between screenshots. Nothing to build for ADS.
- **TAC SPRINT: BROKEN — genuinely missing on touch.** The stick can never set `sprint_held`: `_update_stick` clamps the stick to exactly `STICK_TAC` (1.15) while the feed requires strictly greater (`> STICK_TAC`). Tac sprint, the tac-raise spring, tac FOV kick/tilt and stamina drain are all unreachable on a phone (keyboard Shift is the only trigger). This is the real find of Phase 1.
- **SLIDE (from a run): CODE WORKS, on-device UNPROVEN — not proven broken.** The state machine, eye-height drop (1.7 → 0.7), FOV kick, slide-cant spring and `slide_progress` all pass headless (existing GUT + probe). On the emulator I never once created the precondition (sprinting at tap time): 4 runs, every SLIDE tap landed while stationary or pinned against a wall — a tooling limit (lim tap latency 2–4 s + swipe veering left into the wall), not a slide bug. The playtest's "camera stayed at standing height" is fully consistent with taps landing while stationary.
- **SLIDE (from tac sprint): BROKEN in code.** A slide started with `sprint_held` true is cancelled in the SAME frame it starts (the cancel branch runs after the start branch in one `_physics_process`). It charges the 0.25 stamina cost and never becomes visible. Moot on touch today (tac is unreachable), but it must be fixed or tac→slide stays dead even after the tac gate is fixed.

## Evidence 0 — button centres (pixel-bbox method, Stream B's lesson)
Measured from `c02-match.png` (white text-pixel bbox = button centre; text is centred in the button):
- SLIDE **(1028, 119)**, ADS **(1321, 266)**, FIRE (1321, 119) — all match the `BTN_LAYOUT` layout math to ≤1 px (SLIDE predicted (1028,120), ADS (1321,267)). Every tap in this diagnosis was at a true centre. (FIRE re-confirms Stream B's (1321,120).)

## Evidence 1 — ADS works (video)
`out/b12-stream-c/c04-ads-train.mp4` (24 s, 8 taps at ADS true centre, 10 fps frame dump in `ads-frames/`):
- After every tap, for 2–3 frames (~0.2–0.3 s), the gun moves up-left toward screen centre — frame f031 (t=3.0) shows the muzzle near the crosshair vs the hip pose in f025. Wood-pixel centroid dips to cx≈565–603 (baseline ≈611) at t≈2.9, 4.8, 7.0, 10.2, 13.1, 15.5, 17.4, 19.5 — one dip per tap.
- World features scale away from screen centre during the dip (yellow-crate centroid (709,217) → (727,221)), the direction of an FOV narrowing; magnitude is partial, as expected for a momentary tap caught mid-pulse.
- Code path (complete): ADS button `button_down` → `_set_ads(true)` (`touch_ui.gd`) → `combat.toggle_ads(true)` (`player_combat.gd:307-312`, `is_ads = on and not is_tac_sprinting`) → `viewmodel.set_ads(true)` → ADS spring (stiffness 500 / damping 31) → gun HIP_POS → ADS_POS + FOV 80 → 60 (`viewmodel.gd`, `_update_ads_blend` / `_update_fov`). GUT `test_viewmodel_states.gd` (ADS spring overshoot/settle) passes.
- Consequence: on a real phone, HOLDING ADS sustains the centred gun + zoom. The playtest used taps, so it could only ever see the flicker.

## Evidence 2 — tac sprint unreachable via touch (GUT probe + emulator)
- Probe (run, then deleted — it asserted the buggy behaviour; see §5): after a 500 px drag straight up from the stick base, `_stick == (0.0, 1.15)`, length **1.1500 == STICK_TAC exactly**. `_update_stick` clamps (`touch_ui.gd:782-783`: `if mag > STICK_TAC: local = local.normalized() * STICK_TAC`), while the feed is strict (`touch_ui.gd:1097`: `movement.sprint_held = stick.length() > STICK_TAC or KEY_SHIFT`). 1.15 > 1.15 is false, so `sprint_held` is never true from the stick, `is_tac_sprinting` never true, speed caps at RUN 5.5, stamina never drains.
- Emulator corroboration: during ~4 s of full-stick running in slide runs 1–2, the stamina bar stayed full and the gun stayed at hip — no tac raise, no tac FOV kick. Downstream tac machinery exists and passes headless (`test_viewmodel_states.gd` tac-raise spring; `test_movement_build11.gd` tac stamina/tilt) — only the input gate is dead.
- The ONLY tac trigger today is keyboard Shift (desktop). There is no Sprint button in `BTN_LAYOUT`.

## Evidence 3 — run→slide works in code (GUT)
- Existing `test_slide.gd` + `test_viewmodel_states.gd`: **25 tests, 160 asserts, all pass** (`out/b12-stream-c/gut-phase1.log`).
- Probe: SLIDE button → `_on_slide_pressed` → `movement.crouch_pressed = true`; full-stick run (speed 5.5) + tap → `Pose.SLIDE`, `is_sliding`, `slide_progress` 0 → ~0.5 → ends on the 1.2 s timer.
- Slide start gate (`player_movement.gd:170`): `crouch_pressed and speed > SLIDE_MIN_SPEED (5.0) and cooldown <= 0 and pose != SLIDE/PRONE`. Eye heights: stand 1.7 / slide 0.7 (`game_config.gd`), eased over 0.15 s; FOV kick +10 slide; camera roll 8°; slide-cant spring in `viewmodel.gd` reads `movement.is_sliding` only. All present and green headless.

## Evidence 4 — tac→slide cancels in the same frame (GUT probe)
- Probe: `sprint_held = true`, full stick, 120 frames → tac sprinting at 7.0, stamina 0.333. `crouch_pressed = true`, 1 physics frame → stamina **0.333 → 0.078** (the slide STARTED and charged its 0.25 cost) but pose is **STAND (0), not SLIDE (2)**.
- Cause (`player_movement.gd:209`, runs AFTER the start branch at :170 in the same `_physics_process`): `if current_pose == Pose.SLIDE and sprint_held and wish_mag > 0.5: _end_slide(); _stand_up()`. Any held sprint — including the sprint that got you INTO the slide — cancels it instantly. The cancel must be edge-triggered (a fresh sprint press after the slide starts), not level-triggered.

## Evidence 5 — emulator slide runs: precondition never created (tooling, not a slide bug)
Exact BUILD 11 APK (MD5 887de7ecc8a74001df2f6d12f07bab51), Limrun instance `android_usea_01m98ak4h5fvdagj1wqfem2jwp`, screen 1616×720. Method: `scroll up` at the stick base (288,600) to hold the stick forward, `tap` SLIDE (1028,119) mid-swipe, video-recorded, frames analysed at 10 fps (frame-diff + gun-pixel centroid).
- Run 1 (`c07-slide-run1.mp4`): scroll grabbed the stick (player ran from t=2.0), but the swipe veers left and the player hit the left wall at t≈6.3 and stopped. Both SLIDE taps (t≈10, 13–17) landed while stationary (speed ~0) → correctly no slide.
- Run 2 (`c11-slide-run2.mp4`): same — player ran, hit the wall at t≈6.5; three staggered taps all landed at t≈9, after finger-up, stationary.
- Run 3 (`c12-slide-run3.mp4`): player STARTED against the wall (run 2's end state); taps landed while pinned to the wall.
- Run 4 (`c14-slide-run4.mp4`, best setup: open ground, sprint north): player ran t=1.9–3.4, reached the wall again at t≈5.1 (veer-left); the tap (returned t=6) landed as the player arrived at the wall. Frames f052–f054 show the gun still at hip, no cant, no camera drop.
- In NONE of the four runs did the camera drop below standing height or the gun cant — but in none of them was the player sprinting in open ground when the tap landed. `lim android tap` takes ~2–4 s from launch to touch (node startup, worse in parallel), while a swipe lasts ~4 s and the swipe veers left into the wall ~20 m from spawn. The valid on-device test needs either a real phone (hold stick + tap SLIDE) or a longer open lane / straighter swipe. This is NOT evidence the slide is broken on device.
- Side observation: the periodic frame-diff spikes every ~10 s (t=10.0, 20.0, 30.0, 40.0) with the gun unchanged are probably bots crossing the centre band, not input effects.

## What Phase 2 needs to build (proposed — awaiting Lead sequencing)
1. **Tac gate (touch):** make the stick actually produce tac sprint — e.g. `>= STICK_TAC` in the `sprint_held` feed (`touch_ui.gd:1097`), or clamp to slightly past the edge. This single fix unlocks tac sprint, the tac-raise spring, tac FOV/tilt and stamina drain on touch. (Owned by Stream C: `touch_ui.gd` + `player_movement.gd`.)
2. **Slide-cancel edge trigger:** the slide-cancel branch (`player_movement.gd:209`) must fire only on a FRESH sprint press after the slide starts (or only when sprint is pressed while already sliding), not on a held sprint — otherwise tac→slide stays dead even after fix 1. (Owned by Stream C: `player_movement.gd`.)
3. **No viewmodel.gd work needed for these two fixes** (per this diagnosis): the tac-raise, slide-cant and ADS springs already exist there and pass headless; they only need the flags above to reach them. Sequence with Stream A as ordered — I have NOT edited `viewmodel.gd` (or any source file) in Phase 1.
4. **Verification:** GUT regression tests for (1) stick-past-edge ⇒ `sprint_held` + tac at 7.0, and (2) tac-slide survives >1 frame and lasts its 1.2 s; plus one valid on-device run (real phone preferred — hold stick, tap SLIDE; expect camera 1.7 → 0.7 m + gun cant −29°; hold ADS; hold past-edge stick and watch the gun raise + stamina drain).
5. **ADS: no build needed.** (If the Lead wants the tap experience improved — e.g. ADS toggle on tap — that is a design decision, not a bug fix; hold-zoom is the spec'd behaviour.)

## Files
- This note: `out/b12-stream-c/DIAGNOSIS.md`
- ADS video + frames: `out/b12-stream-c/c04-ads-train.mp4`, `out/b12-stream-c/ads-frames/`
- Slide runs: `out/b12-stream-c/c07-slide-run1.mp4`, `c11-slide-run2.mp4`, `c12-slide-run3.mp4`, `c14-slide-run4.mp4` (+ `slide-frames/`, `slide2-frames/`, `slide3-frames/`, `slide4-frames/`)
- Screenshots: `out/b12-stream-c/c01-launch.png`, `c02-match.png`, `c03-ads.png`, `c05-after-scroll.png`, `c06-match2.png`, `c08-now.png`, `c09-turned.png`, `c10-now.png`, `c13-now.png`
- GUT logs: `out/b12-stream-c/gut-phase1.log` (25/25 pass), `out/b12-stream-c/gut-probe.log` (3/3 probes pass — probe file deleted after the run, it asserted buggy behaviour)
- Source changes in Phase 1: NONE. `viewmodel.gd` untouched (Stream A owns it). Untracked evidence only under `out/b12-stream-c/`.
