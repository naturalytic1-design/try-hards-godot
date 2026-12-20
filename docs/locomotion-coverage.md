# Locomotion coverage matrix (2026-12-15)

Audit against the Animation Shopee locomotion-set checklist (Patrick
2026-12-15). Every number measured on the real UAL rig by
`tools/locomotion_coverage_probe.gd` (stance-foot contact speed,
pelvis travel, first/last pose). No packs bought, no placeholders.

## Root motion vs controller

All locomotion clips are **in-place**: pelvis XZ travel ≤0.002 m per
clip. Controller supplies travel; clips supply gait. No double
movement. Step-match rate = ground speed / clip native plants the
stance foot.

## Coverage

| State | Clip (actual) | Native m/s | Status |
|---|---|---|---|
| Idle | kevin_military_idle + HoldBlend | 0 | ✅ loop pose gap 0.0° |
| Start (idle→move) | — no start clip in any library | — | ⚠️ smooth-damp blend + motion-matching trajectory prediction |
| Walk cycle | bs_walk (aim walk) | 0.87 | ✅ |
| Run/sprint cycle | bs_rifle_run | 2.51 | ✅ loop wraps clean (pose at t=dur = t=0) |
| Tac sprint | bs_rifle_run (TacBlend) | 2.51 | ✅ rate now speed/2.51 |
| Stop | — no stop clip in any library | — | ⚠️ smooth-damp + stride warp |
| Turn in place | procedural (residual + root correction + spine comp + additive shuffle) | stepping | ✅ **2026-12-20**; bs_turn clips retired unwired (root rotated under fixed-length clip); 35° threshold, stand + crouch |
| Turn while moving | BlendSpace2D + orientation warp + banking lean | — | ✅ |
| Strafe L/R | bs_strafe_left / right | 1.25 / 1.25 | ✅ BS family; right mirrored from left 2026-12-19 (pack original 0.66, tools/mirror_strafe_clips.gd) |
| Strafe fast L/R | bs_strafe_run_left / right | 2.75 / 2.75 | ✅ left mirrored from right 2026-12-19 (pack original 2.38) |
| Backpedal | bs_walk_back | 1.00 | ✅ |
| Backpedal fast | bs_run_back | 2.17 | ✅ **wired 2026-12-15** (was banked) |
| ADS walk/strafe/back | bs_walk / strafe / walk_back (aim family) | 0.97 pt | ✅ rate cap raised 2.4→2.8 |
| Crouch idle/walk | Crouch_Idle / Crouch_Fwd | 0 / 0.71 | ✅ rate cap 2.0→2.8; crouch strafe/back ❌ no clips (1D branch) |
| Prone | LayToIdle reversed entry + held lie | — | ⚠️ prone crawl ❌ no clip anywhere |
| Slide | Slide_Start/Hold/Exit 3-phase | — | ✅ |
| Jump | JumpFixed hold (+Jump_Start/Land grip-fixed, banked) | — | ✅ airborne hold; land clip not wired |
| Dive/mantle/ladder | rifle/dive, ClimbUp_1m, ladder_up/down | — | ✅ |
| Death/respawn | Death01 → LayToIdle get-up | — | ✅ no lying↔standing crossfade |
| Hit reaction | bs_hit_reaction + additive flinch | — | ✅ |

## Bug found and fixed: foot slide at game speeds

Blend points sat at UAL ball-bone speeds (Jog 5.88 / Sprint 8.85)
while the substituted Basic Shooter clips' true natives are
0.87–2.51 m/s. Blend vector = body speed (4.8–7.0) with
native = blend magnitude gave rate ≈1.0 — feet slid **2.3 m/s at
walk, 4.5 m/s at tac**. Tac timescale was speed/7 capped 1.5
(3.2 m/s slide). Fix: points at measured natives,
`blended_native_2d` caps at the direction's top native, tac rate =
speed/2.51. Trade-off: cadence rises (rate 1.9 walk / 2.8 tac) —
planted feet over slow legs; game walk speed 4.8 m/s is a sprint
pace and no owned clip is native to it.

## Pose connects

Loop clips wrap cleanly (pose at duration = pose at 0). Cross-clip
first frames differ by phase (walk→run mean 19°) — BlendSpace
`sync=true` phase-aligns cycles; smooth-damp (0.16 s) covers
transitions. Glitch probe after fix: transition max joint step
~22–44°/frame worst bone ball_r (toe flick at high cadence),
pelvis jump ≤0.10 m.

## Remaining gaps (need a source clip, not code)

Start/stop clips, prone crawl, crouch strafe/back, ADS diagonals.
Banked unused: bs_jump (UAL jumpfix preferred), bs_reload (Kevin
reload proven), kevin_run_* (family consistency), Jump_Start/Land.

## Re-audit 2026-12-15 (prone / start-stop / crouch-strafe)

Source GLBs parsed directly (animation names, not docs):

- **Basic Shooter** (`basic-shooter/basic_shooter.glb`, 16 clips):
  aim_idle, fire, hit_reaction, jump, reload, rifle_run, run_back,
  strafe L/R, strafe_run L/R, toss_grenade, turn L/R45, walk,
  walk_back. No prone, no crouch, no start/stop.
- **Kevin** (`kevin-soldier/kevin_soldier.glb`, 9 clips):
  military_idle, rifle_aim/reload/shoot, run fwd/L/R, walk L/R.
  No prone, no crouch, no start/stop.
- **UAL + UAL2** (43 + 43 clips): crouch is `Crouch_Fwd` +
  `Crouch_Idle` only; prone is `LayToIdle` (entry/exit/hold) only;
  no locomotion start/stop (`Jump_Start`, `Slide_Start/Exit` are
  jump/slide phases, already wired as such).

Confirmed missing on the UAL rig: **prone crawl, start clip, stop
clip, crouch strafe L/R, crouch back/diagonals.** Current fallbacks
stand: prone = held lie (body slides without crawl gait), start/stop
= smooth-damp blend, crouch = 1D idle→fwd (strafe/back input plays
the fwd clip at speed rate — direction wrong, height right).

One owned source does have crouch 8-way + a start clip, on the
**retired Mixamo rig**: `character-cinevva-wz-adjusted.glb` —
`Crouch Backward/Left/Right` + 4 diagonals, `Crouch Enter/Exit`,
`Sprint Enter` (sprint start only; still no stop, no prone crawl).
Not wired: `extra_library.tres` is retired as the base and these
clips are not retargeted to the UAL rig. Wiring route if wanted:
clone `tools/retarget_basic_shooter_ual.gd` (same Mixamo bone map;
verify pelvis scale — Cinevva is metre-scale, BS source was cm),
retarget the whole crouch family (no UAL/Cinevva family mix),
upgrade CrouchLocomotion BlendSpace1D→2D, visual gate before ship.

## Interruption matrix (2026-12-15)

Reload/inspect/melee/swap/fire, body OneShots + viewmodel states.
Rules: combat §3 reload interrupted only by swap/tac-sprint (death
too); §4 fire cancels inspect; inspect refused during any action.

| Interrupt | Before | After fix |
|---|---|---|
| Swap during reload | VM flags cleared by draw; **body ReloadShot + hold ran to full duration under the draw** | `CharacterAnimation.cancel_reload()` from `_start_draw` + combat notify |
| Tac-sprint / mantle-lock / death cancel reload | Combat cancelled ammo/state only; **body + VM clip kept reloading** (VM poll cleared flags, arms clip finished) | Combat `_cancel_reload` notifies body + `Viewmodel.cancel_reload()` (flags + clip back to idle) |
| Melee during reload | VM `play_melee` cleared reload flags → combat poll **restarted reload clip from zero** and killed melee | Reload timer runs under swing (§3); state returns to RELOAD; body knife masks reload OneShot, hold expires on schedule |
| Melee / reload-full / hide during inspect | Inspect flag/timer kept running under the new action | All three `cancel_inspect()` first (reload/swap/fire already did) |
| Fire during reload (stray call) | VM state clobbered RELOAD→FIRE→IDLE while reload flag ran | `fire()` cancels inspect, does not clobber reload/melee/draw state |
| Fire↔reload, inspect during action, swap during melee/inspect | Clean (OneShot chain order; inspect refused; draw clears melee) | unchanged |

Tests: `test/test_anim_interruption.gd` (body + viewmodel matrix).
