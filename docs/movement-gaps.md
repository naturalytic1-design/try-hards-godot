# Movement gaps — audit + gap report (Movement stream, Phase 1)

Branch `100x/pvp-rebuild`, HEAD `8cd06f9` (lead: register AudioManager autoload).
Audited against `scripts/player_movement.gd` (361 lines, read in full),
`scripts/game_config.gd`, `scripts/character_animation.gd`,
`scripts/player_combat.gd` (read-only — Combat stream owns it) and
`scripts/touch_ui.gd` (input wiring, read-only).

Verdict up front: **all four named behaviours exist in some form, but none
is complete.** The state machine has the poses and most of the entries; what
is missing is the *transitions between* the low poses, plus one trigger that
can almost never fire. No rebuild needed — the fixes are small, clean
state-machine transitions (Phase 2 plan at the bottom).

## Verdict table

| Item | Verdict | What exists | Genuinely missing |
|---|---|---|---|
| (a) Prone | EXISTS, partial | `Pose.PRONE`, eye 0.5 m, collider 0.68 m, prone speed 2.0, entries via drop-shot + dive landing | No STAND→CROUCH, no CROUCH→PRONE, no PRONE→CROUCH/STAND except jump; prone ADS recoil mult |
| (b) Mantle / climb | EXISTS, partial | `_try_mantle`, 0.7–1.4 m, low/med, `extra/mantle` OneShot | Jump pre-empts the mantle trigger; ray dead zone 0.7–1.2 m; MANTLE pose never persists a frame |
| (c) Slide-cancel | EXISTS, mostly | Jump mid-slide → standing bunny hop, momentum kept, lands at sprint speed; ADS allowed mid-slide | No slide→sprint cancel on sprint input (despite the header comment); no stand-up after a slide ends on its timer — player stuck crouched; jump can rarely be eaten on the jump frame itself (see below) |
| (d) Drop-shot | EXISTS | `drop_shot()`, wired to fire + Crouch in combat | Prone ADS recoil reduction; `drop_shot()` is a no-op from SLIDE |

## (a) Prone — EXISTS, partial

**Exists (with lines):**
- `Pose.PRONE` — `scripts/player_movement.gd:30`.
- Eye height 0.5 m — `GameConfig.PRONE_VIEW_HEIGHT` (`game_config.gd:72`),
  applied in `_update_pose_height` (`player_movement.gd:314`, PRONE/DIVE arm).
  Eases over 0.15 s (`POSE_HEIGHT_LERP_SECS`).
- Profile: capsule height 0.68 m in PRONE (`player_movement.gd:314` block,
  `collider_height = 0.68`), vs 1.8 standing / 1.34 crouched.
- Prone speed 2.0 m/s — `GameConfig.PRONE_SPEED` (`game_config.gd:74`),
  applied as the target speed in PRONE (`player_movement.gd`, target-speed block).
- Entry 1 — drop-shot: `drop_shot()` (`player_movement.gd:217-221`):
  STAND/CROUCH → PRONE, velocity × 0.3.
- Entry 2 — dive landing: `_land_prone()` (`player_movement.gd:253-254`),
  called when a DIVE lands (`player_movement.gd:182`).
- Animation: PRONE shares the crouch branch — `character_animation.gd:673`
  (`crouched = pose == CROUCH or pose == PRONE`), and `drive_remote`
  maps `RemoteState.PRONE` the same way (`character_animation.gd:751`).
  There is no prone-loop clip; the deep crouch is the stand-in (noted in
  the driver header, accepted).

**Genuinely missing:**
1. **No STAND→CROUCH transition at all.** Holding CROUCH at low speed does
   nothing. `crouch_pressed` only starts a slide, and only above 5.0 m/s
   (`player_movement.gd:117`). The CROUCH button in `touch_ui.gd:406-407`
   is a hold button, but the state machine never reads `crouch_held` on
   the ground except for dive (mid-slide, `player_movement.gd:135`) and
   G-slide (landing, `:173`). So crouch-walk is unreachable without
   sliding first.
2. **No CROUCH→PRONE transition.** The only ways into PRONE are drop-shot
   (which needs firing) and dive landing. Holding CROUCH while crouched
   should drop to prone (BO6: hold crouch from crouch = prone).
3. **No PRONE→CROUCH and no PRONE→STAND except jumping.** `_stand_up()`
   (`player_movement.gd:265-266`) is called only from the jump block
   (`:160`). Releasing CROUCH, or sprinting, does not stand the player up.
4. **Consequence — stuck crouched after a timer slide end.**
   `_end_slide()` (`:236-241`) lands in CROUCH, and nothing ever leaves
   CROUCH except a jump. After a slide ends on its timer the player
   crouch-walks at 2.5 m/s until they jump. (The jump-cancel exit is
   fine — it stands the player up; see (c).) Same trap for PRONE. This
   is the single most visible gap.
5. **Prone ADS recoil reduction: missing.** No `prone_ads_recoil_mult`
   exists anywhere in the repo (grep: zero hits). Combat spread applies
   `crouch_mult` only for `Pose.CROUCH` (`player_combat.gd:135-136`) —
   PRONE gets no spread bonus — and recoil lives in the viewmodel
   (`viewmodel.gd:284-291`, `add_recoil`, feel `recoil_scale` only).
   Phase 2 adds the multiplier on the movement side; the combat/viewmodel
   read is a `player_combat.gd` touch and is left for the lead (see Phase 2).

## (b) Mantle / climb — EXISTS, partial

**Exists (with lines):**
- `_try_mantle()` — `player_movement.gd:268-297`. Two raycasts: chest ray
  at feet + 1.2 m forward `MANTLE_REACH` 0.9 m, then a downward ray to
  find the ledge top. Accepts ledge heights 0.7–1.4 m
  (`MANTLE_MIN_HEIGHT` / `MANTLE_MAX_HEIGHT`, `game_config.gd:60-62`),
  low ≤ 1.1 m / med above (`MANTLE_MED_HEIGHT`, `:61`).
- Animation: `play_mantle(tall)` fires the `extra/mantle` OneShot
  (`character_animation.gd`, MantleShot node); the clip lookup was fixed
  in Round 5 and is pinned by `test_logic.gd` (mantle clip test).
- On success the player is pulled onto the ledge
  (`dest = ledge top + forward * 0.4`, velocity zeroed).

**Genuinely missing / broken:**
1. **The trigger is pre-empted by the jump, so it almost never fires.**
   `_try_mantle()` is called only when `jump_held and is_on_floor()`
   (`player_movement.gd:189-190`), *after* the jump block (`:154-162`).
   On the frame jump is pressed, the jump fires first, the player leaves
   the floor, and the mantle check fails. Mantle only fires in the 0.35 s
   post-landing window (`_land_slow_timer` blocks the re-jump, so the
   player is grounded + holding jump). The primary path — walk up to a
   ledge, hold jump, mantle — never fires. The fix is one reorder:
   try mantle *before* the jump when grounded and a ledge is in reach.
2. **Ray dead zone: ledges 0.7–1.2 m can never mantle.** The chest ray
   sits at feet + 1.2 m, so it passes clean over any ledge below 1.2 m.
   The documented 0.7–1.4 m window is really 1.2–1.4 m in practice.
   Fix: lower the ray, or add a second lower ray / a shape sweep.
3. **`Pose.MANTLE` never persists a frame.** `_try_mantle` sets
   `current_pose = MANTLE` (`:287`) and then `= STAND` (`:296`) in the
   same call. It is a teleport + OneShot, not a state. Net has no MANTLE
   to replicate either (`RemoteState` has no MANTLE). Acceptable as-is —
   the climb is instant — but the pose value is dead; note it, don't
   build on it.
4. **Redundancy note (not a bug):** `MANTLE_MAX_HEIGHT` 1.4 m is below
   `JUMP_HEIGHT` 1.8 m, so every mantle-able ledge is directly jumpable.
   Mantle's value is the animation/feel, not reach. Do not raise the
   mantle max above jump height without a design decision.
5. No mantle cooldown — harmless while the trigger is this narrow, but
   revisit if the trigger widens (a held jump at a ledge base would
   re-fire every frame it is grounded).

## (c) Slide-cancel — EXISTS, partial

**Exists (with lines):**
- Slide: sprinting > 5.0 m/s + Crouch tap (`player_movement.gd:117`),
  `_start_slide` (`:223-234`) at 120% of sprint, 1.2 s, any direction.
- **Slide-cancel into bunny hop: works — and it lands you sprinting.**
  Jump mid-slide calls `_end_slide()` then jumps
  (`player_movement.gd:154-159`). Air speed is clamped to
  `BHOP_MAX_SPEED` 8.0, so the 7.15 m/s slide momentum survives the hop.
  Landing clamps horizontal velocity to sprint 5.5 (`:176-180`). And the
  player lands STANDING: the jump block calls `_end_slide()` (-> CROUCH)
  and then `_stand_up()` — the second `if` re-reads the pose the first
  call just set (`:157-160`). That fall-through is implicit and fragile,
  but the outcome is the BO6 one: cancel the slide with a jump and you
  are back on your feet at sprint speed. Phase 2 should make it
  explicit (end slide -> STAND on jump-cancel) rather than relying on
  the re-read.
- **Slide-cancel into ADS: works.** ADS is combat-owned
  (`player_combat.gd:265-270`, `toggle_ads`); it refuses only while tac
  sprinting, and tac sprint is off during a slide, so ADS engages
  mid-slide and stays engaged through a jump-cancel. Movement never
  blocks it. There is no `ads_held` input on the movement side — and
  none is needed for this.

**Genuinely missing:**
1. **No slide→sprint cancel on sprint input, despite the header comment.**
   The file header says "sprint again cancels back to full sprint", but
   no code path ends a slide on sprint input. The slide exits are: timer
   expiry → CROUCH, jump → STAND + hop (see above), hold Crouch 0.25 s
   → DIVE, steep uphill → timer 0 → CROUCH. Only the jump exit stands
   the player up.
2. **No stand-up after a timer-expiry slide end.** When the slide ends
   on its 1.2 s timer the player is CROUCHED, and sprinting for a full
   second afterwards still leaves them crouch-walking at 2.5 m/s (proved
   headless). The jump-cancel is the only slide exit that stands you up.
3. **A jump can be eaten on the jump frame itself (flaky, harness-observed).**
   On the frame the jump fires, `is_on_floor()` can still read true
   after `move_and_slide` (floor snap 0.5) — so the landing branch runs
   on the same frame, sets `_vertical_speed = -0.5`, and the jump never
   leaves the ground, plus a 0.35 s re-jump lockout. Seen once while
   testing the slide-cancel (probe: jump frame showed `floor=true`,
   `landslow=0.333`, `vy=0` the next frame). It did not reproduce on
   demand — it depends on the body's sub-frame y-phase against the
   floor, which oscillates ±0.015 m during a sprint — so it is
   intermittent in the harness and, by the same code path, intermittent
   in the real game. Holding Jump masks it (auto re-jump after the
   lockout), which is why it reads as "the jump didn't register".
   Phase 2 fix: skip the landing branch on the frame the jump just
   fired (e.g. a `_just_jumped` guard).
3. Minor: `speed` is one frame stale after the landing clamp — `speed`
   is computed before the landing block clamps `velocity`
   (`player_movement.gd`, order in `_physics_process`). Cosmetic; the
   velocity itself is clamped correctly. Not fixing in Phase 2 unless
   the lead wants it.

## (d) Drop-shot — EXISTS

**Exists (with lines):**
- `drop_shot()` (`player_movement.gd:217-221`): STAND/CROUCH → PRONE,
  velocity × 0.3 (the stop-and-drop).
- Wired: `player_combat.gd:96-98` — firing while `crouch_held` calls
  `movement.drop_shot()` *before* the hitscan, so the shot still fires
  (`try_fire` decrements ammo first, `:93-95`). The CROUCH button is a
  hold (`touch_ui.gd:406-407`), the SLIDE button is a separate tap
  (`touch_ui.gd:536-539`, sets `crouch_pressed`), so firing + holding
  CROUCH is a real input combination, not a conflict with slide.
- Proved headless: firing with Crouch held drops ammo by exactly 1 AND
  lands in PRONE, and a second shot still fires from PRONE
  (`test/test_movement_gaps.gd`).

**Genuinely missing:**
1. **Prone ADS recoil reduction** — see (a) #5. Same gap, listed here
   because the task names it under drop-shot: prone should be the
   steadiest ADS pose, and today it is not.
2. **`drop_shot()` is a no-op from SLIDE** (guard is STAND/CROUCH only).
   Firing + Crouch mid-slide does nothing — the slide continues. Minor;
   the slide→crouch→drop-shot path exists via slide end. Leave unless
   the lead wants slide→prone directly.

## Cross-cutting finding

The low-pose graph is a dead end, not a web. The only transitions *into*
CROUCH are slide-end / G-slide; the only transitions *out* of CROUCH or
PRONE are jump (`_stand_up`) or drop-shot/dive entries *into* PRONE.
There is no CROUCH↔STAND, no CROUCH→PRONE, no PRONE→CROUCH, and no
sprint-to-stand. Every gap in this report is one of those missing edges.

## Phase 2 plan (NOT done — blocked, see below)

Do only after the Combat stream's `combat:` commit lands
(`git log --oneline` — no such commit at audit time; Combat's footstep
signal `stepped` is uncommitted in the working tree of
`scripts/player_movement.gd`). Then, in `scripts/player_movement.gd`
only, as state-machine transitions:

1. **STAND→CROUCH:** `crouch_held` on the ground, speed ≤ slide
   threshold → CROUCH (eye 1.2 m, crouch-walk 2.5). Must not fire while
   sprinting (that is the slide path) and must not fight the slide tap.
2. **CROUCH→PRONE:** `crouch_held` while CROUCHED (hold, ~0.15–0.25 s
   so a slide-end tap does not instantly prone the player) → PRONE.
3. **PRONE→CROUCH / CROUCH→STAND:** release CROUCH from PRONE → CROUCH;
   release CROUCH from CROUCH, or `sprint_held` + move input → STAND.
   This single edge also fixes "stuck crouched after a slide ends on its
   timer".
4. **Slide→sprint cancel:** `sprint_held` + forward input mid-slide →
   `_end_slide()` + STAND (not CROUCH), speed kept at sprint. (The
   jump-cancel already stands the player up — make that explicit in the
   jump block instead of relying on the `_end_slide`/`_stand_up`
   fall-through.)
5. **Mantle trigger reorder:** attempt `_try_mantle()` *before* the jump
   block when grounded + `jump_held`; only jump if no mantle fired.
   Mantle takes priority over jump near a ledge (BO6 behaviour).
6. **Mantle ray dead zone:** lower the chest ray or add a second ray so
   the documented 0.7–1.4 m window is real (0.7–1.2 m ledges currently
   invisible to the ray).
7. **Prone ADS recoil:** add `prone_ads_recoil_mult` (movement side, e.g.
   a `GameConfig` const ~0.6 + a readable var) — and **stop there**.
   Applying it to spread/recoil lives in `player_combat.gd` /
   `viewmodel.gd`, which this stream must not touch; note it for the lead.
8. **Jump-eaten guard:** skip the landing branch on the frame the jump
   just fired (a `_just_jumped` flag set in the jump block), so a
   slide-cancel or plain jump is never eaten by the floor snap + landing
   clamp on its own first frame.
9. Keep every existing movement test green; flip the 8 pending gap tests
   in `test/test_movement_gaps.gd` to live assertions (remove the
   `pending()` + `return` lines) as each transition lands.

## Test inventory (`test/test_movement_gaps.gd`)

14 passing against current code (prove what exists) + 8 pending
(written first, marked with `pending()` + an explicit `return` — this
GUT version's `pending()` marks but does not stop the test, so the
return keeps it pending with 0 asserts and no failures; the suite stays
green and nothing fakes a pass):

- Passing: drop-shot lowers eye height 0.5 m + capsule 0.68 m; prone
  moves at 2.0 m/s; prone via drop-shot from CROUCH; prone via dive
  landing; drop-shot fires while shooting (ammo −1, stays PRONE, second
  shot fires); mantle onto a 1.3 m ledge; mantle refuses 1.5 m and 2.0 m;
  jump onto a 1.3 m ledge (integration); too-high wall blocks
  (integration); slide-cancel jump keeps momentum (standing hop,
  > 5.0 m/s); slide-cancel landing keeps sprint speed (lands standing,
  still 5.5 after 30 frames); slide end on its timer leaves the player
  crouched (documents the stuck-crouch gap); slide-cancel into ADS (ADS
  engages mid-slide, survives the cancel).
- Pending (gap): STAND→CROUCH on hold; CROUCH→PRONE on hold;
  slide→sprint cancel; stand up after a slide ends on its timer;
  PRONE→STAND on sprint; mantle on a 1.0 m ledge; mantle on first jump
  press (no jump impulse); `prone_ads_recoil_mult` exists and is < 1.0.
