# WZ animation pack integration (2026-12-16)

Architecture: the pack profile (`scripts/wz_animation_profile.gd`,
timings/fades/priority/manifest) is integrated into the existing
`CharacterAnimation` / `BlendEngine` / `AdditiveDriver` stack — no
competing system. `BlendEngine` exposes the profile transition
table; `CharacterAnimation` builds the OneShots with profile fades
and profile durations (timescale = clip length / profile duration);
`AdditiveDriver` adds head stabilization and weapon
counter-rotation from the profile constants; torso bank uses the
profile bank target/cap/response. Reload clips, timing and
interactions are untouched.

New authored content lives in `assets/characters/wz_library_ual.res`
(loaded as `wz`, shared/cached like `cinevva`/`authored`), built by
`tools/author_wz_clips.gd` with the same FK + two-bone-IK authoring
machinery as `tools/author_prone_sprintstop.gd`. Every clip is
in-place on the UAL 65-bone rig (66 tracks: 65 rotations + pelvis
position), verified in the tool: IK targets exact, no floor
penetration, loop seams closed, pelvis travel measured.

## Coverage matrix (semantic manifest → actual clip)

Status key: FOUND = clip already in a loaded library on the UAL
rig; RETARGETED = source clip retargeted to UAL by an existing
tool; AUTHORED = original keyframed/derived tracks authored for
this project; NEEDS AUTHORING = no verified clip yet (never
aliased to an unrelated clip); BLOCKED = cannot be produced with
current sources.

| Semantic clip | Actual clip | Status |
|---|---|---|
| idle_rifle_low_ready | kevin/kevin_military_idle | RETARGETED |
| walk_forward | shooter/bs_walk | RETARGETED |
| walk_backward | shooter/bs_walk_back | RETARGETED |
| walk_left | shooter/bs_strafe_left | RETARGETED |
| walk_right | shooter/bs_strafe_right | RETARGETED |
| run_forward | shooter/bs_rifle_run | RETARGETED |
| run_backward | shooter/bs_run_back | RETARGETED |
| run_left | shooter/bs_strafe_run_left | RETARGETED |
| run_right | shooter/bs_strafe_run_right | RETARGETED |
| run_forward_left | wzfullfix/WZ_Run_Diagonal_Fwd_Left | AUTHORED |
| run_forward_right | wzfullfix/WZ_Run_Diagonal_Fwd_Right | AUTHORED |
| run_back_left | wzfullfix/WZ_Run_Diagonal_Back_Left | AUTHORED |
| run_back_right | wzfullfix/WZ_Run_Diagonal_Back_Right | AUTHORED |
| sprint_enter | wz/WZ_Sprint_Enter (fallback cinevva/sprint_enter) | AUTHORED |
| sprint_loop | shooter/bs_rifle_run | RETARGETED |
| sprint_stop | wz/WZ_Sprint_Stop (fallback authored/sprint_stop) | AUTHORED |
| sprint_stop_left | wz/WZ_Sprint_Stop_Left (fallback authored/sprint_stop_left) | AUTHORED |
| sprint_stop_right | wz/WZ_Sprint_Stop_Right (fallback authored/sprint_stop_right) | AUTHORED |
| sprint_stop_180 | wz/sprint_stop_180 | AUTHORED |
| tactical_sprint_loop | wz/tactical_sprint_loop | AUTHORED |
| walk_to_sprint | wz/walk_to_sprint | AUTHORED |
| ads_idle | shooter/bs_aim_idle | RETARGETED |
| ads_walk_forward | shooter/bs_walk | RETARGETED |
| ads_walk_backward | shooter/bs_walk_back | RETARGETED |
| ads_strafe_left | shooter/bs_strafe_left | RETARGETED |
| ads_strafe_right | shooter/bs_strafe_right | RETARGETED |
| ads_diagonal_forward_left | wz/ads_diagonal_forward_left | AUTHORED |
| ads_diagonal_forward_right | wz/ads_diagonal_forward_right | AUTHORED |
| pivot_left_90 | wz/pivot_left_90 | AUTHORED |
| pivot_right_90 | wz/pivot_right_90 | AUTHORED |
| pivot_left_180 | wz/pivot_left_180 | AUTHORED |
| pivot_right_180 | wz/pivot_right_180 | AUTHORED |
| crouch_enter | cinevva/crouch_enter | RETARGETED |
| crouch_exit | cinevva/crouch_exit | RETARGETED |
| crouch_idle | extra/Crouch_Idle | FOUND |
| crouch_forward | rigfix/crouch_fwd | RETARGETED |
| crouch_backward | rigfix/crouch_back | RETARGETED |
| crouch_left | rigfix/crouch_left | RETARGETED |
| crouch_right | rigfix/crouch_right | RETARGETED |
| prone_enter | rigfix/ProneEntry | AUTHORED |
| prone_hold | rigfix/ProneHold | AUTHORED |
| prone_crawl_forward | authored/prone_crawl_forward | AUTHORED |
| prone_crawl_backward | authored/prone_crawl_backward | AUTHORED |
| prone_crawl_left | authored/prone_crawl_left | AUTHORED |
| prone_crawl_right | authored/prone_crawl_right | AUTHORED |
| prone_exit | rigfix/ProneExit | AUTHORED |
| jump_start | rigfix/JumpStartFixed | RETARGETED |
| jump_air_loop | jumpfix/JumpFixed | FOUND |
| jump_land_light | wz/jump_land_light | AUTHORED |
| jump_land_heavy | wz/jump_land_heavy | AUTHORED |
| slide_enter | slidefix/SlideStartFixed | FOUND |
| slide_loop | slidefix/SlideHoldFixed | FOUND |
| slide_exit | slidefix/SlideExitFixed | FOUND |
| dive | rifle/dive | RETARGETED |
| dive_recover | wz/dive_recover | AUTHORED |

51 of 55 semantic clips resolve to a verified loaded clip. The
four standing run diagonals remain NEEDS AUTHORING: the locomotion
BlendSpace2D triangulates them from the forward/back/strafe-run
points, and no diagonal run source exists in the loaded libraries
to retarget; a pose-blend derivation at run cadence is the
follow-up (the ADS diagonals below prove the method at walk
cadence). `ads_diagonal_back_left/right` are also authored and
wired (beyond the manifest).

## Authored WZ clips (tools/author_wz_clips.gd)

- `walk_to_sprint` 0.46 s — phase-aligned gait blend walk→run,
  cadence ramps between the two gaits, progressive forward lean.
  Fires when sprint starts from walk/run speed; `sprint_enter`
  covers the from-standstill drive steps.
- `sprint_stop_180` 0.62 s — braking plant, pelvis yaws ~118°
  toward the reversed travel direction, chest lags, head stays
  threat-facing, hips re-square into the aim stance. Fires on
  direction reversal at sprint end.
- `pivot_left/right_90` 0.42 s, `pivot_left/right_180` 0.62 s —
  foot-driven pivots: plant foot pivots, free foot steps around
  (left/right authored with swapped foot roles, grip targets
  chest-relative — not mirrored clip data). Pelvis yaw travel
  measured 58° (90) / 117° (180) with re-square, because body yaw
  is camera-owned in game; a clip ending facing backward would
  double-rotate. Fire on sharp direction change at 1.2–4.8 m/s.
- `ads_diagonal_*` 1.20 s loops — 50/50 phase-aligned blends of
  the axial aim gait with the true strafe gait; measured foot
  travel is diagonal (x and z both 0.27–0.49 m). Wired as
  AdsLocomotion BlendSpace2D points at (±0.62, 0.62) /
  (±0.68, −0.68).
- `dive_recover` 0.78 s — prone sprawl → forearm push → knee
  under → staggered aim stance, right hand keeps the rifle.
  Fires only when a dive ends standing; dive→prone keeps the
  prone hold.
- `jump_land_light` 0.34 s / `jump_land_heavy` 0.58 s — dip
  depth pelvis 0.60 m / 0.36 m, feet planted via leg IK, chest
  brace. Selected by airtime (heavy > 1.0 s).
- `tactical_sprint_loop` 0.733 s loop — deeper drive lean,
  rifle carried higher/closer (chest-relative grip IK), swing-leg
  stride exaggeration; distinct from the sprint gait by clip,
  posture and carry together.

## Timing / blend integration notes

- Profile durations drive the transient timers and timescales:
  sprint enter 0.62 s, sprint stop 0.78 s, walk_to_sprint 0.46 s,
  pivots 0.42/0.62 s, crouch enter/exit 0.38/0.34 s, jump start
  0.22 s, land light/heavy 0.34/0.58 s. OneShot fades are the
  profile fade_in/fade_out values.
- Slide and prone-entry fades keep their measured values
  (slide exit fade-out 0.25 s, prone entry fade-in 0.35 s —
  earlier frame-measured fixes); slide/dive/prone durations are
  gameplay-state driven, not clip timers.
- ADS blend reaches full inside the profile ads_enter duration
  (0.18 s); ADS blend position uses profile direction damping.
  Torso bank keeps its measured turn gain with the profile cap
  (11.5°) and response — the profile bank_target gain alone
  reads 0.067 rad at a 2.6 rad/s turn, under the design roll.
- Priority order (death > mantle > dive > slide > prone >
  land > sprint transition > crouch > locomotion > upper body)
  is exposed via `BlendEngine.wz_priority/wz_can_interrupt` and
  enforced by chain position + transient cancellation: pivots
  never fire over sprint-stop/land/full-body states, and
  slide/dive/prone/mantle/death cancel every transient.
- Stride-rate clamp: the profile helper (0.72–1.65) is
  integrated as `BlendEngine.wz_stride_rate`. Standing
  locomotion step-matching keeps its measured cap: clip natives
  (run 2.51 m/s) against game speeds (sprint 5.5, tac 7.0 m/s)
  need rate ≈2.2–2.8 to plant the stance foot; capping at 1.65
  would trade cadence for ~1.4 m/s foot skating. Closing that
  gap needs faster-native source gaits, not a lower cap.

## Verification

- `tools/author_wz_clips.gd` — author + verify (IK exact, floor,
  loop seam, pelvis yaw/travel per clip).
- `tools/wz_inventory.gd` — every loaded library/clip below.
- `test/test_wz_profile.gd` — profile helpers, manifest
  resolution, tree fades, pivot/stop-180/walk-to-sprint/land/
  dive-recover wiring, additive head/weapon counter, reload
  untouched.
- Showcase: `tools/wz_showcase.tscn` → `out/wz-pack/`.

## WZ authored pack (character-ual-wz-animations.glb)

Six keyframed clips authored against the UAL 65-bone rig
(195 tracks each = translation/rotation/scale for every bone),
extracted by `tools/build_wz_animation_library.gd` into
`assets/characters/wz_authored_library_ual.res` and merged into
the loaded `wz` library alongside the gap clips above — the
existing `cinevva`/`authored` clips remain as fallbacks. The
authored arm tracks swing free, so grip-fixed derived copies
(`wzfix` library, slidefix/jumpfix pattern: grip-pose arms +
rifle-grip CCD + muzzle fix, legs/pelvis/spine authored) are what
the OneShots play, with the raw `wz` clips as the next fallback.

- `WZ_Sprint_Enter` 0.60 s — idle weight release into the first
  sprint stride, settling onto the sprint-loop phase. Preferred
  SprintEnter source at timescale 1.0, 0.60 s timer
  (walk/run-speed sprint starts still play `walk_to_sprint`).
- `WZ_Sprint_Stop` / `_Left` / `_Right` 0.52 s — braking arc:
  centre-of-mass drop, lead-foot plant (side variants shift the
  plant and pelvis weight transfer), chest/head recovery to a
  grounded neutral. Preferred SprintStop sources at timescale
  1.0, 0.52 s timer; reversal at sprint end still plays
  `sprint_stop_180`.
- `WZ_Run_Pivot_Left` / `_Right` 0.44 s — running plant-and-turn:
  hips prepare, chest leads, head counter-scans, torso re-squares
  on the new forward line. No root rotation in the clip; the
  movement controller owns world yaw. Fire at run/sprint speed
  (≥4.8 m/s) on a sharp travel-direction change (>1.15 rad) or a
  fast controller yaw flick (>3.4 rad/s), 0.44 s + 0.20 s
  cooldown, suppressed by ADS/crouch/prone/slide/dive/mantle/
  sprint-stop/landing and cancelled by slide/dive/prone/mantle/
  death. Driven from the shared local/remote/bot core, so peers
  see the same clip from replicated speed/direction/yaw.
- Verification: `test/test_wz_authored.gd` (clip inventory,
  preference + scale/timers, stop variants, pivot threshold/
  cooldown/yaw, interruption, remote parity, reload untouched);
  showcase `tools/wz_authored_showcase.tscn` → `out/wz-authored/`.

## WZ full-body expansion (WZ_Fullbody_Movement_Expansion.glb)

44 generated clips (195 tracks each) + 42 aliases of existing
UAL-retargeted clips banked in `wz_fullbody_library_ual.res`
(build report: `docs/wz-fullbody-library-build.md`, 0 missing
aliases). Only the visual-QA-passing subset loads at runtime
(`wz_fullbody_wired_ual.res` → `wzfull`, grip-fixed `wzfullfix`
copies played):

- Run diagonals (4) — Locomotion BlendSpace2D points at
  (±1.77, ±1.77) (measured foot X range 0.28 m, Z 1.17 m,
  0.933 s cycle). Fills the run-diagonal manifest gap.
- Sprint-forward diagonals (2) — points at (±2.12, 2.12).
  Omni-sprint only; tactical sprint stays forward-only on the
  TacBlend branch, no backward/diagonal-back sprint points.
- `WZ_Slide_Cancel` 0.36 s — slide ending at ≥4.8 m/s cancels
  into sprint-ready; slower slide ends keep the push-up exit.

Banked, not wired (existing systems already cover them or the
adaptation did not beat the incumbent in QA): walk/run/sprint
axial + strafe + walk diagonals (Basic Shooter rifle family),
sprint left/right/backward/back-diagonals, jump start/air/land
(rigfix/jumpfix), slide start/loop/exit + directional slides
(slidefix; body already yaws to travel direction), run pivot
180 L/R (existing wz pivot-180), and all 42 aliases (already
wired under their original names). The pack's
`retarget_required` GLBs (transitions/dive/mantle/mantle-med)
were not retargeted; equivalent project assets already exist.
Verification: `test/test_wz_fullbody.gd`; QA showcase
`tools/wz_fullbody_showcase.tscn` → `out/wz-fullbody/` (all 38
new generated clips grip-fixed in-game), wired segments in
`out/wz-authored/` segments 10–12.

## Loaded library inventory

Every AnimationLibrary `CharacterAnimation` loads on the UAL rig
(rig's own imported clips, shared retargeted/authored libraries,
and the derived rigfix/slidefix/jumpfix/aimfix/trimmed caches),
as printed by `tools/wz_inventory.gd`.

### `(rig)`

| Clip | Duration | Tracks | Loop |
|---|---|---|---|
| Walk_Formal | 1.333s | 56 | linear |
| Walk | 1.333s | 56 | linear |
| Sword_Idle | 1.667s | 56 | none |
| Sword_Attack | 1.533s | 56 | none |
| Swim_Idle | 3.333s | 56 | linear |
| Swim_Fwd | 1.333s | 56 | linear |
| Sprint | 0.667s | 56 | linear |
| Spell_Simple_Shoot | 0.500s | 56 | none |
| Spell_Simple_Idle | 2.100s | 56 | linear |
| Spell_Simple_Exit | 0.433s | 56 | none |
| Spell_Simple_Enter | 0.533s | 56 | none |
| Sitting_Talking | 2.933s | 56 | linear |
| Sitting_Idle | 1.667s | 56 | linear |
| Sitting_Exit | 1.033s | 56 | none |
| Sitting_Enter | 1.300s | 56 | none |
| Roll | 1.467s | 56 | none |
| Push | 2.667s | 56 | linear |
| Punch_Jab | 0.867s | 56 | none |
| Punch_Cross | 1.000s | 56 | none |
| Pistol_Shoot | 0.633s | 56 | none |
| Pistol_Reload | 1.667s | 56 | none |
| Pistol_Idle | 1.667s | 56 | linear |
| Pistol_Aim_Up | 0.167s | 56 | none |
| Pistol_Aim_Neutral | 0.167s | 56 | none |
| Pistol_Aim_Down | 0.167s | 56 | none |
| PickUp_Table | 0.833s | 56 | none |
| Jump_Start | 1.333s | 56 | none |
| Jump_Land | 1.267s | 56 | none |
| Jog_Fwd | 0.933s | 56 | linear |
| Interact | 2.000s | 56 | none |
| Idle_Torch | 1.267s | 56 | linear |
| Idle_Talking | 2.933s | 56 | linear |
| Idle | 2.500s | 56 | linear |
| Hit_Head | 0.433s | 56 | none |
| Hit_Chest | 0.333s | 56 | none |
| Fixing_Kneeling | 5.200s | 56 | none |
| Driving | 1.667s | 56 | linear |
| Death01 | 2.400s | 56 | none |
| Dance | 1.000s | 56 | linear |
| Crouch_Idle | 2.933s | 56 | linear |
| Crouch_Fwd | 2.000s | 56 | linear |
| A_TPose | 2.500s | 56 | none |
| Jump | 2.500s | 56 | linear |

### `aimfix`

| Clip | Duration | Tracks | Loop |
|---|---|---|---|
| FireFixed | 0.633s | 57 | none |
| AimFixed | 0.167s | 57 | linear |

### `jumpfix`

| Clip | Duration | Tracks | Loop |
|---|---|---|---|
| JumpLandFixed | 1.267s | 57 | none |
| JumpStartFixed | 1.333s | 57 | none |
| JumpFixed | 2.500s | 57 | none |

### `rigfix`

| Clip | Duration | Tracks | Loop |
|---|---|---|---|
| JumpLandFixed | 1.250s | 53 | none |
| JumpStartFixed | 0.633s | 53 | none |
| ProneExit | 0.900s | 66 | none |
| ProneEntry | 0.900s | 66 | none |
| ProneHold | 1.000s | 66 | linear |
| crouch_fwd | 2.000s | 53 | linear |
| crouch_back_right | 2.000s | 53 | linear |
| crouch_back_left | 2.000s | 53 | linear |
| crouch_back | 2.000s | 53 | linear |
| crouch_fwd_left | 2.000s | 53 | linear |
| crouch_fwd_right | 2.000s | 53 | linear |
| crouch_left | 2.000s | 53 | linear |
| crouch_right | 2.000s | 53 | linear |

### `slidefix`

| Clip | Duration | Tracks | Loop |
|---|---|---|---|
| SlideExitFixed | 0.500s | 56 | none |
| SlideHoldFixed | 2.000s | 56 | linear |
| SlideStartFixed | 0.833s | 56 | none |

### `wz`

| Clip | Duration | Tracks | Loop |
|---|---|---|---|
| tactical_sprint_loop | 0.733s | 66 | linear |
| sprint_stop_180 | 0.620s | 66 | none |
| pivot_right_90 | 0.420s | 66 | none |
| pivot_right_180 | 0.620s | 66 | none |
| pivot_left_180 | 0.620s | 66 | none |
| jump_land_light | 0.340s | 66 | none |
| jump_land_heavy | 0.580s | 66 | none |
| dive_recover | 0.780s | 66 | none |
| ads_diagonal_forward_right | 1.200s | 66 | linear |
| ads_diagonal_forward_left | 1.200s | 66 | linear |
| ads_diagonal_back_right | 1.200s | 66 | linear |
| ads_diagonal_back_left | 1.200s | 66 | linear |
| pivot_left_90 | 0.420s | 66 | none |
| walk_to_sprint | 0.460s | 66 | none |

### `authored`

| Clip | Duration | Tracks | Loop |
|---|---|---|---|
| sprint_stop_right | 0.920s | 66 | none |
| sprint_stop_left | 0.920s | 66 | none |
| prone_crawl_right | 1.800s | 66 | linear |
| prone_crawl_left | 1.800s | 66 | linear |
| prone_crawl_backward | 1.700s | 66 | linear |
| sprint_stop | 0.920s | 66 | none |
| prone_crawl_forward | 1.600s | 66 | linear |

### `shooter`

| Clip | Duration | Tracks | Loop |
|---|---|---|---|
| bs_aim_idle | 3.100s | 53 | linear |
| bs_fire | 0.300s | 53 | none |
| bs_rifle_run | 0.733s | 53 | linear |
| bs_hit_reaction | 0.467s | 53 | none |
| bs_reload | 3.333s | 53 | none |
| bs_jump | 0.633s | 53 | none |
| bs_strafe_left | 1.000s | 53 | linear |
| bs_run_back | 0.567s | 53 | linear |
| bs_strafe_run_left | 0.567s | 53 | linear |
| bs_strafe_right | 1.467s | 53 | linear |
| bs_strafe_run_right | 0.700s | 53 | linear |
| bs_toss_grenade | 3.233s | 53 | none |
| bs_turn_left | 0.933s | 53 | none |
| bs_turn_right45 | 1.033s | 53 | none |
| bs_walk | 1.400s | 53 | linear |
| bs_walk_back | 1.433s | 53 | linear |

### `kevin`

| Clip | Duration | Tracks | Loop |
|---|---|---|---|
| kevin_military_idle | 2.360s | 52 | linear |
| kevin_rifle_reload | 1.720s | 52 | none |
| kevin_rifle_shoot | 0.840s | 52 | none |
| kevin_run_left | 0.640s | 53 | linear |
| kevin_run_right | 0.640s | 53 | linear |
| kevin_walk_right | 0.840s | 53 | linear |
| kevin_walk_left | 0.840s | 53 | linear |
| kevin_run_forward | 0.640s | 53 | linear |
| kevin_rifle_aim | 2.360s | 52 | linear |

### `cinevva`

| Clip | Duration | Tracks | Loop |
|---|---|---|---|
| sprint_enter | 0.833s | 53 | none |
| crouch_fwd | 2.000s | 53 | linear |
| crouch_enter | 0.833s | 53 | none |
| crouch_back_right | 2.000s | 53 | linear |
| crouch_back_left | 2.000s | 53 | linear |
| crouch_back | 2.000s | 53 | linear |
| crouch_exit | 0.833s | 53 | none |
| crouch_fwd_left | 2.000s | 53 | linear |
| crouch_fwd_right | 2.000s | 53 | linear |
| crouch_left | 2.000s | 53 | linear |
| crouch_right | 2.000s | 53 | linear |
| jump_start | 1.333s | 53 | none |
| jump_land | 1.250s | 53 | none |

### `trimmed`

| Clip | Duration | Tracks | Loop |
|---|---|---|---|
| DeadTrimmed | 2.400s | 56 | none |

### `rifle`

| Clip | Duration | Tracks | Loop |
|---|---|---|---|
| grenade_throw | 2.000s | 23 | none |
| dive | 1.042s | 48 | none |
| knife_swing | 2.000s | 22 | none |
| ladder_idle | 2.917s | 53 | linear |
| rifle_ads_strafe | 2.000s | 53 | linear |
| rifle_ads_idle | 2.000s | 53 | linear |
| ladder_up | 1.250s | 53 | linear |
| ladder_down | 1.250s | 53 | linear |
| rifle_ads_walk | 2.000s | 53 | linear |
| rifle_hipfire | 2.000s | 52 | none |
| rifle_reload | 2.000s | 22 | none |
| rifle_swap | 2.000s | 23 | none |
| tac_sprint | 2.000s | 23 | linear |

### `extra`

| Clip | Duration | Tracks | Loop |
|---|---|---|---|
| Walk_Formal | 1.333s | 56 | linear |
| Walk | 1.333s | 56 | linear |
| Sword_Idle | 1.667s | 56 | none |
| Sword_Attack | 1.533s | 56 | none |
| Swim_Idle | 3.333s | 56 | linear |
| Swim_Fwd | 1.333s | 56 | linear |
| Sprint | 0.667s | 56 | linear |
| Spell_Simple_Shoot | 0.500s | 56 | none |
| Spell_Simple_Idle | 2.100s | 56 | linear |
| Spell_Simple_Exit | 0.433s | 56 | none |
| Spell_Simple_Enter | 0.533s | 56 | none |
| Sitting_Talking | 2.933s | 56 | linear |
| Sitting_Idle | 1.667s | 56 | linear |
| Sitting_Exit | 1.033s | 56 | none |
| Sitting_Enter | 1.300s | 56 | none |
| Roll | 1.467s | 56 | none |
| Push | 2.667s | 56 | linear |
| Punch_Jab | 0.867s | 56 | none |
| Punch_Cross | 1.000s | 56 | none |
| Pistol_Shoot | 0.633s | 56 | none |
| Pistol_Reload | 1.667s | 56 | none |
| Pistol_Idle | 1.667s | 56 | linear |
| Pistol_Aim_Up | 0.167s | 56 | none |
| Pistol_Aim_Neutral | 0.167s | 56 | none |
| Pistol_Aim_Down | 0.167s | 56 | none |
| PickUp_Table | 0.833s | 56 | none |
| Jump_Start | 1.333s | 56 | none |
| Jump_Land | 1.267s | 56 | none |
| Jog_Fwd | 0.933s | 56 | linear |
| Interact | 2.000s | 56 | none |
| Idle_Torch | 1.267s | 56 | linear |
| Idle_Talking | 2.933s | 56 | linear |
| Idle | 2.500s | 56 | linear |
| Hit_Head | 0.433s | 56 | none |
| Hit_Chest | 0.333s | 56 | none |
| Fixing_Kneeling | 5.200s | 56 | none |
| Driving | 1.667s | 56 | linear |
| Death01 | 2.400s | 56 | none |
| Dance | 1.000s | 56 | linear |
| Crouch_Idle | 2.933s | 56 | linear |
| Crouch_Fwd | 2.000s | 56 | linear |
| A_TPose | 2.500s | 56 | none |
| TreeChopping | 0.967s | 56 | linear |
| Walk_Carry | 2.000s | 56 | linear |
| Zombie_Walk_Fwd | 1.333s | 56 | linear |
| strafe_left | 1.067s | 53 | linear |
| Sword_Regular_B_Rec | 1.033s | 56 | none |
| Consume | 1.333s | 56 | none |
| ClimbUp_1m | 0.667s | 56 | none |
| Chest_Open | 1.367s | 56 | none |
| Farm_Harvest | 2.500s | 56 | none |
| Yes | 2.500s | 56 | none |
| Farm_PlantSeed | 2.767s | 56 | none |
| Farm_Watering | 3.800s | 56 | none |
| Hit_Knockback | 0.833s | 56 | none |
| Idle_FoldArms | 2.500s | 56 | linear |
| Idle_Lantern | 2.500s | 56 | linear |
| Sword_Regular_C | 2.000s | 56 | none |
| strafe_right | 1.067s | 53 | linear |
| Idle_No | 2.500s | 56 | linear |
| Sword_Regular_Combo | 3.000s | 56 | none |
| Idle_Rail | 2.500s | 56 | linear |
| Idle_Rail_Call | 2.500s | 56 | none |
| Idle_Shield | 2.500s | 56 | linear |
| Idle_Shield_Break | 1.067s | 56 | none |
| Idle_TalkingPhone | 2.933s | 56 | linear |
| LayToIdle | 1.533s | 56 | none |
| Melee_Hook_Rec | 0.600s | 56 | none |
| Melee_Hook | 0.467s | 56 | none |
| NinjaJump_Idle | 2.000s | 56 | linear |
| NinjaJump_Land | 1.267s | 56 | none |
| NinjaJump_Start | 0.967s | 56 | none |
| OverhandThrow | 1.333s | 56 | none |
| Shield_Dash | 1.100s | 56 | none |
| Shield_OneShot | 0.833s | 56 | none |
| Sword_Block | 1.233s | 56 | none |
| Slide_Start | 0.833s | 56 | none |
| Slide_Exit | 0.500s | 56 | none |
| Sword_Dash | 1.567s | 56 | none |
| Zombie_Idle | 1.333s | 56 | linear |
| Zombie_Scratch | 1.800s | 56 | none |
| Sword_Regular_B | 0.533s | 56 | none |
| Sword_Heavy_Combo | 4.333s | 56 | none |
| Sword_Regular_A | 0.433s | 56 | none |
| Sword_Regular_A_Rec | 0.967s | 56 | none |
| Slide | 2.000s | 56 | none |
| Jump | 2.500s | 56 | none |