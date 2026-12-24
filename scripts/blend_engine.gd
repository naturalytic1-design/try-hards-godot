## BlendEngine — the animation blending engine (BUILD 10, Patrick 2026-12-06:
## "just build the blending engine instead").
##
## What it owns (single source of truth; character_animation.gd is the thin
## wiring layer that applies these decisions to the AnimationTree):
##   1. The TRANSITION TABLE — every fade / lerp / damp / xfade time in the
##      tree. No magic numbers in the driver; every time below is the one
##      the tree is built with and the tests assert.
##   2. The LOCOMOTION BLEND SPACE layout — a 2D BlendSpace2D (forward speed
##      + strafe speed), points at the MEASURED clip natives
##      (docs/clip-speeds.md). The old 1D space could not represent strafe
##      direction at all; the strafe clips existed unused in the library.
##   3. DAMPED BLEND PARAMETERS — the blend vector eases toward its target
##      (move_toward at LOCOMOTION_DAMP_RATE) instead of jumping, so a
##      speed step never pops the pose in one frame. Evidence (baseline
##      probe, test_blend_engine.gd): undamped, sprint->idle rotated a leg
##      63.6 deg in one frame (pop ratio 127); idle->walk moved the spine
##      0.183 m in one frame (ratio 8.68).
##   4. The EXIT POLICY — OneShot exits use FADE_OUT, never ABORT. Measured
##      (diag4, Godot 4.7.2): ABORT cuts the clip in ONE frame (slide hips
##      0.169 -> 1.022 m in a single frame); FADE_OUT blends back over the
##      node's fadeout_time (hips 0.16 -> 1.03 m over ~19 frames). The old
##      code's comment claimed ABORT "blends back over its fadeout_time" —
##      false in this Godot version. Every transient exit (slide-cancel,
##      jump landing, dive->prone, mantle end) goes through exit_request().
##   5. The ADDITIVE LAYER's constants — the AdditiveDriver (a
##      SkeletonModifier3D, same pattern as TwistDriver) applies recoil kick
##      and sway on top of the animated pose; the times/gains live here.
##
## Out-of-hull positions are FINE (diag5): a blend position beyond the
## outermost point (tac sprint (0, 7.0) vs top point 3.01; strafe bot
## (4, 0) vs strafe point 1.06) holds the nearest clip — no NaN, no
## inverted weights. The blend vector is deliberately NOT clamped to the
## hull, so current_blend() keeps returning the true speed magnitude.
## Backward: no standing backward locomotion clip exists (only Crouch
## Backward 0.57), so the (0, -0.92) point reuses the forward Walk
## clip — the same compromise as the old 1D space (forward-run-while-
## moving-backward). A backward clip is a mocap follow-up, not this build.
## Strafe L/R: NO UAL strafe clips exist — the points name the Stage 2
## retarget targets ("extra/strafe_left/right"); until the retarget
## lands the tree warns and skips them, and strafing blends the nearest
## forward clip (the old 1D behaviour).
## STRAFE (BUILD 11, Stream B — retarget LANDED 2026-12-06):
## "extra/strafe_left/right" are retargeted from the Mixamo full16
## strafe clips (tools/retarget_strafe_ual.gd, direct-track sampling —
## the AnimationPlayer.seek() tight-loop approach does not advance the
## pose, and the UAL "root" bone carries a -90 deg X rest rotation that
## the retarget must remove from the pelvis local pose/rotation).
## Measured natives on the UAL rig (foot-travel, 2026-12-06):
## 1.39 m/s both sides (source measured 1.19-1.20; the UAL leg geometry
## makes the step longer). The strafe points give the BlendSpace2D its
## non-collinear spread — the temporary Walk triangulation anchors that
## stood in for them (BUILD 11 Stage 1) are REMOVED with the retarget.
## Backward still has no clip: forward Walk at (0, -0.92) is the
## documented compromise — do NOT fake it with a reversed forward clip.
class_name BlendEngine
extends RefCounted

# Positions are the MEASURED natives of the clips actually substituted
# in character_animation._build_tree (locomotion coverage audit
# 2026-12-15, tools/locomotion_coverage_probe.gd, stance-foot contact
# speed on the UAL rig): bs_walk 0.87, bs_rifle_run 2.51,
# bs_strafe_left/right 1.25 (right mirrored from left 2026-12-19,
# tools/mirror_strafe_clips.gd; pack original was 0.66), bs_walk_back 1.00.
# The old positions (Jog 5.88 / Sprint 8.85) were UAL ball-bone
# contact speeds that do not match step x cadence, and with the
# Basic Shooter clips substituted the blend sat between walk/run at
# rate ~1.0 while the body travelled 4.8-7.0 m/s — feet slid
# 2.3-4.5 m/s. Points at true natives + step-match rate
# (speed / native_at_blend) plants the stance foot.
const LOCOMOTION_POINTS_2D := [
	["extra/Idle", Vector2(0.0, 0.0)],
	["extra/Walk", Vector2(0.0, 0.87)],
	["extra/Jog_Fwd", Vector2(0.0, 2.51)],
	["extra/strafe_left", Vector2(-1.25, 0.0)],
	["extra/strafe_right", Vector2(1.25, 0.0)],
	["extra/Walk", Vector2(0.0, -1.00)], # backward: bs_walk_back substituted (real backpedal)
]
# Fast-direction points added in _build_tree when the banked Basic
# Shooter clips exist (measured natives, same probe):
const FAST_STRAFE_LEFT_NATIVE := 2.75 # bs_strafe_run_left (mirrored from right 2026-12-19; pack original 2.38)
const FAST_STRAFE_RIGHT_NATIVE := 2.75 # bs_strafe_run_right
const RUN_BACK_NATIVE := 2.17 # bs_run_back (banked, now wired)
const RUN_NATIVE := 2.51 # bs_rifle_run (also the tac gait clip)
# Contact natives (TPV audit 2026-12-24, tools/tpv_anim_audit_dec24):
# ankle stance velocity at rate 1.0. The stride/cycle natives above
# are AVERAGE body speed; a running gait's stance foot moves faster
# than average (flight phase), so step-matching rate = speed/stride
# native over-speeds the clip and the stance foot skates backward
# (measured 22 cm/step at walk 4.8, test_foot_slide failing on main).
# Rate = speed/contact native plants the ankle and drops cadence to
# a readable band. Strafe contact == stride native (no flight), so
# only forward/back tops differ.
const RUN_CONTACT_NATIVE := 3.00 # bs_rifle_run: ankle stance vel
# 3.33, ball-plant sweep optimum ~3.0 (rate 1.60 at walk 4.8:
# signed ball slide -0.47 m/s, 15 cm/step vs 22 at stride rate;
# tools/tpv_anim_audit_dec24 rate sweep 2026-12-24)
const RUN_BACK_CONTACT_NATIVE := 2.53 # bs_run_back ankle stance vel
const FAST_STRAFE_CONTACT_NATIVE := 2.78 # bs_strafe_run ankle stance vel

## --- Transition table (seconds unless noted) ---
## Responsive band (Blood Strike reference): 0.1-0.2 s feels responsive;
## above 0.3 s the character feels drunk. All values below sit in band
## (the transient fadeout is 0.25 s — the top of the band — because a
## full-body slide/jump exit needs the extra frames to read as a landing,
## not a cut; diag4 measured the 0.25 s fadeout completing in ~19 frames).
const FADE_IN_ACTION := 0.08 # swap / knife / grenade entries
const FADE_IN_FIRE := 0.04 # §3 Layer B: fire is additive-class, restarted
	# each shot with a short 0.04 s fade (the torso accent is the
	# AdditiveDriver recoil kick; the FireShot OneShot animates arms)
const FADE_IN_RELOAD := 0.10 # reload entries (slightly slower read than fire)
const FADE_OUT_ACTION := 0.15 # upper-body action exits (natural end)
const FADE_IN_TRANSIENT := 0.08 # jump / slide / dive entries
const FADE_OUT_TRANSIENT := 0.25 # jump / slide / dive exits (slide-cancel, landing, dive->prone)
const FADE_IN_MANTLE := 0.10 # mantle entry
const FADE_OUT_MANTLE := 0.20 # mantle exit (climb end)
const FADE_IN_HEAVY := 0.17 # knockback-class full-body displacement
	# OneShots ONLY (Hit_Knockback). BUILD 11 Stream J: the 0.08 s
	# action band is too short for a clip that whips the body from
	# vertical to horizontal in 4 frames (reel peak 13.21, x100 vs
	# local idle) — the fade only softens the first 1-2 frames. 0.17 s
	# sits inside the 0.15-0.20 s band the diagnosis recommends. Do NOT
	# apply it to the 0.08 s action band: fire/reload/aim are measured
	# clean at 0.08 s and would only get duller. The game has no
	# knockback OneShot yet (no hit reactions in CharacterAnimation) —
	# the reel wires it; the game picks it up when one lands.
const FADE_IN_PRONE_ENTRY := 0.35 # prone entry OneShot (reversed
	# LayToIdle). BUILD 11 Stream J: the 0.08 s transient fade starts
	# the lie-down from whatever mid-stride pose the sprint cycle was
	# in and has 3 frames to morph it (reel peak 14.45, x72 vs idle).
	# 0.35 s (7 frames at 20 fps) is the 0.35-0.50 s band the diagnosis
	# recommends; the damped blend bleeds 6.0 -> ~1.8 m/s over the same
	# window, so the morph starts from near-idle, not mid-sprint.
	# Prone EXIT keeps FADE_IN_TRANSIENT: its clip starts lying and
	# the hold it fades in from is lying too, so 0.08 s is clean there.
const PRONE_BLEND_RATE := 1.1 # per second: the ProneBlend crawl space
	# ramps 0 -> 1 over ~0.9 s, matching the rig-overhaul prone
	# entry/exit clips (rigfix ProneEntry/ProneExit, 0.9 s pose chain
	# stand -> crouch -> prone-crawl hold, head +Z like the crawl).
	# The old 0.65/s matched the 1.53 s reversed LayToIdle, whose hold
	# was supine head -Z — blending that into the +Z crawl flipped the
	# body, so entry/hold/exit were rebuilt facing +Z together.
	# BUILD 11 Stream J: the old CROUCH_LERP_RATE (10/s) slammed the
	# hold from a mid-sprint pose to lying-flat in 0.1 s UNDER the
	# entry OneShot, so the first 2 frames of every prone entry were
	# a fast morph the fade-in could not mask. At 1.1/s the crawl
	# space arrives exactly when the entry clip ends (and leaves
	# exactly when the exit clip ends), so the clip — not the blend —
	# does the visible work. Crouch keeps CROUCH_LERP_RATE (10/s):
	# crouch is a 0.1 s lower, not a 0.9 s lie-down.
const XFADE_DEATH := 0.25 # Alive -> Dead crossfade (was already 0.25, kept)
const XFADE_START := 0.0 # Start -> Alive: explicit zero (Start has no pose;
	# entry is by travel("Alive") — see character_animation._build_tree)
# Lying <-> standing is NEVER crossfaded (BUILD 11 Stream J): a linear
# xfade between poses ~1 m apart in pelvis height has no clean
# intermediate — the midpoint is a collapsed body (reel: bbox height
# 363 -> 40 px, mask area dipping to 434 mid-morph; longer fades only
# show the melt for longer). The transitions below are clip-played:
# Respawn plays LayToIdle (lying -> standing), so each crossfade joins
# two poses that already match.
const XFADE_LYING := 0.10 # Dead -> Respawn: lying-flat hold -> the
	# get-up clip's lying-flat first frame. Both flat; the 0.10 s only
	# covers the small limb-pose difference between the two lying poses.
const XFADE_GETUP := 0.10 # Respawn -> Alive: get-up clip's standing
	# end pose -> idle. Both standing; the 0.10 s covers the small
	# pelvis-height difference (LayToIdle ends ~0.66 m, idle ~0.88 m).
# XFADE_RESPAWN (0.25) is DELETED: the old Dead -> Alive crossfade was
# the melt itself (lying-flat <-> standing). Respawn goes through the
# Respawn state now; there is no direct Dead -> Alive transition.

## Lerp rates (per second) for the Blend2 branches that were already
## damped and measured clean in the baseline: ADS 8/s, crouch 10/s.
const ADS_LERP_RATE := 8.0
const TAC_BLEND_RATE := 6.0 # tac-sprint Blend2 ramp (Step 2; a BlendSpace
	# point at 7.0 mixed gaits at sprint speed and slid feet 21 cm/step)
const CROUCH_LERP_RATE := 10.0
## Turn-in-place (Patrick 2026-12-20, procedural): the discrete
## bs_turn_left/right45 OneShots are retired — a fixed 0.93/1.03 s
## stepping clip cannot match a continuously rotating root, so the
## feet skated while the body yawed underneath. Instead the driver
## tracks a yaw RESIDUAL (desired facing - body facing): below
## TURN_THRESHOLD_RAD the feet stay planted and the spine compensates
## toward the aim (AdditiveDriver aim-yaw); past the threshold the
## root corrects toward the desired facing at TURN_STEP_RATE while an
## additive leg shuffle steps. One signal (turn_step) drives root,
## spine and shuffle, so they can never disagree.
const TURN_IN_PLACE_MAX_SPEED := 0.6 # m/s; above this locomotion covers turning
const TURN_THRESHOLD_RAD := 0.61 # ~35 deg residual before the feet step
const TURN_STEP_RATE := 3.4 # rad/s root correction while stepping
const TURN_STEP_RATE_MAX := 6.0 # correction cap when residual is large
const TURN_SPINE_MAX := 0.55 # rad spine compensation cap (~31 deg)
const TURN_SHUFFLE_HZ := 2.4 # shuffle steps/s at base correction rate
const TURN_SETTLE_RAD := 0.04 # residual under this = stepped home

## One turn-in-place integration step. `residual` is desired-minus-body
## yaw (rad, + = desired is to the left); `turn_rate` advances the
## desired facing; when stepping, the root correction eats the
## residual. Returns [residual, stepping, correction_rate] where
## correction_rate is the signed rad/s the BODY yaw moves this frame
## (root correction) — the shuffle amplitude/frequency read it.
## Ineligible (moving / prone / slide / airborne...): residual decays
## at facing-track rate and stepping stops — locomotion owns facing.
static func turn_step(residual: float, stepping: bool, turn_rate: float,
		eligible: bool, delta: float) -> Array:
	if not eligible:
		var decayed := move_toward(residual, 0.0, 12.0 * delta)
		return [decayed, false, 0.0]
	residual = wrapf(residual + turn_rate * delta, -PI, PI)
	if not stepping and absf(residual) >= TURN_THRESHOLD_RAD:
		stepping = true
	var correction := 0.0
	if stepping:
		# Ease the correction near home so the root does not stop dead;
		# scale up when the residual is large (fast flick) so lag is
		# bounded instead of growing for the whole turn.
		var rate := TURN_STEP_RATE + 2.0 * maxf(0.0, absf(residual) - TURN_THRESHOLD_RAD)
		rate = minf(rate, TURN_STEP_RATE_MAX)
		rate *= clampf(absf(residual) / 0.35, 0.35, 1.0)
		correction = signf(residual) * rate
		residual = move_toward(residual, 0.0, rate * delta)
		if absf(residual) < TURN_SETTLE_RAD and absf(turn_rate) < 0.3:
			residual = 0.0
			stepping = false
			correction = 0.0
	return [residual, stepping, correction]

## Spine compensation for a residual: the upper body twists toward
## the desired facing while the feet are planted / catching up.
static func turn_spine_comp(residual: float) -> float:
	return clampf(residual, -TURN_SPINE_MAX, TURN_SPINE_MAX)

## --- Crouch height ownership (Patrick 2026-12-20) ---
## ONE channel owns pelvis height at a time. Before this, the
## CrouchBlend ramped (smooth 0.14 s) WHILE the crouch enter/exit
## OneShot played the same stand<->crouch height change on top of it:
## two drivers, double dip on entry / double rise on exit, worst
## during the OneShot fade-in when both were partially weighted.
## Now the OneShot owns height through its fade-in; the blend holds
## still until the shot is at full weight (masking the branch), then
## ramps UNDERNEATH the masked branch so it has arrived before the
## shot fades out onto it. Slide->crouch is the same family with its
## own tuned crossfade: the fresh recover clip rises 0.30 -> 0.70 m
## (measured world pelvis, tools/crouch_turn_showcase probe), which
## suits slide->stand (0.88 m) but overshoots crouch (0.47 m) and
## fell back down on the generic 0.25 s transient fade. Destination
## crouch therefore fades the recover out at the crouch-height
## crossing (~0.11 s into the 0.167 s clip; earlier/shorter popped
## the thigh, blend-engine slide->crouch ratio 4.27 -> 1.91 tuned)
## over a shorter crossfade,
## with the blend ramped fast underneath the slide/recover shots so
## it is home before the fade reveals it.
## Plan fields: delay = blend hold (s, = shot fade-in), smooth =
## blend smooth-damp time under the mask, recover_secs = when the
## recover fade-out starts (slide family), fade_out = crossfade.
const CROUCH_HEIGHT_PLANS := {
	"enter": {"delay": 0.10, "smooth": 0.09, "fade_out": 0.12},
	"exit": {"delay": 0.10, "smooth": 0.08, "fade_out": 0.12},
	"slide_to_crouch": {"delay": 0.0, "smooth": 0.06,
		"recover_secs": 0.11, "fade_out": 0.18},
	"slide_to_stand": {"delay": 0.0, "smooth": 0.14,
		"recover_secs": 0.167, "fade_out": 0.25},
	"blend_only": {"delay": 0.0, "smooth": 0.14, "fade_out": 0.0},
}

static func crouch_height_plan(kind: String) -> Dictionary:
	return CROUCH_HEIGHT_PLANS.get(kind, CROUCH_HEIGHT_PLANS["blend_only"])

## Damping rate for the locomotion blend vector (m/s per second).
## At 60 fps a frame moves the blend at most 12/60 = 0.2 m/s — a small
## pose delta, never a pop — while a 2 m/s step (walk<->sprint) arrives
## in ~0.17 s and a full 0->7 m/s step in ~0.58 s. The local player's
## speed is accel-limited anyway, so in normal play the damped blend
## tracks within a frame or two; the rate exists for the abrupt steps
## (respawn, teleport, net state changes).
const LOCOMOTION_DAMP_RATE := 12.0

## Natives for step matching: the first moving point (Walk 0.98) is
## the floor (below it the rate would divide by ~0), the fastest point
## (Sprint 8.85) is the ceiling. CORRECTED 2026-12-11 (Step 2 §10
## foot-slide): the 2026-12-06 foot-travel natives (Walk 0.92,
## Jog 2.49, Sprint 3.01) used step-length x cadence, which
## under-measures running gaits with a flight phase — the body
## travels during flight, so separation at strike is not the step.
## Stance contact-point (ball) speed, both feet agreeing to 3
## decimals: Walk 0.98, Jog_Fwd 5.88, Sprint 8.85. At the old
## natives feet slid ~11.8 cm/step at walk/sprint; game speeds now
## play near rate 1.0. Crouch_Fwd 0.579 (foot-travel, kept).
const FIRST_MOVING_NATIVE := 0.87
const MAX_NATIVE := 2.75

## Strafe cadence cap (Patrick 2026-12-19: "the legs are too fast").
## Pure step matching plays the fast-strafe clip (0.70 s loop, native
## 2.75) at rate 1.66 at walk-strafe speed (4.56 m/s) and 1.90 at
## sprint-strafe (5.23 m/s) — a 0.42/0.37 s leg cycle, ~5 steps/s,
## which reads as a scramble. Cap the rate as movement becomes
## strafe-dominant: forward keeps the caller's max (foot plant
## unchanged), pure strafe caps at 1.0 (Patrick 2026-12-19 "reduce
## it to 1x": the clip's native cadence, 0.70 s cycle), diagonals
## interpolate by strafe share. Trade-off, deliberate: strafe feet
## slide more instead of planting — calmer legs over exact plant,
## the CODM readability choice. Longer-stride strafe clips would
## remove the trade-off; none exist in the library.
const STRAFE_RATE_MAX := 1.0

static func step_rate_cap(dir: Vector2, base_max: float) -> float:
	var total: float = absf(dir.x) + absf(dir.y)
	if total < 0.001:
		return base_max
	var strafe_share: float = absf(dir.x) / total
	return lerpf(base_max, STRAFE_RATE_MAX, strafe_share)

## --- Additive layer (AdditiveDriver) ---
const RECOIL_PITCH_MAX := 0.12 # rad (~7 deg) spine pitch-back at full kick
const RECOIL_DECAY_SECS := 0.15 # kick decays to zero in ~0.15 s
# Recoil recovery is a damped spring, not a linear ramp (anim-stack
# tune 2026-12-17): linear decay stopped dead at zero, so torso pitch
# velocity popped every shot; the spring carries velocity through
# zero into a small recovery dip, the CODM/Blood Strike read.
const RECOIL_SPRING_K := 420.0
const RECOIL_SPRING_C := 32.0 # zeta ~0.78: one small undershoot
const SWAY_MAX := 0.10 # rad max spine yaw from sway
const SWAY_DAMP_RATE := 8.0 # per second, sway eases toward its target
const SWAY_TURN_GAIN := 0.05 # spine yaw per rad/s of turn rate (camera-driven sway)
# Additive springs (smooth_damp times): sway/lean/posture carry
# velocity instead of move_toward's instant start/stop.
const SWAY_SMOOTH_TIME := 0.12
const LEAN_SMOOTH_TIME := 0.14
const POSTURE_SMOOTH_TIME := 0.18
# Breathing layer: idle torso never sits frozen. ~13 breaths/min
# idle, slower + shallower in ADS (held-breath read), suppressed by
# locomotion speed in AdditiveDriver.set_breathing_context().
const BREATH_HZ_IDLE := 0.22
const BREATH_HZ_ADS := 0.16
const BREATH_PITCH_RAD := 0.014 # total spine pitch over 3 bones
const BREATH_ROLL_RAD := 0.005

## --- Layer C procedural (ENGINE-SPEC §3, Step 2) ---
## Pitch aim-offset: look pitch bends the spine over 3 bones
## (spine_01/02/03) so other players/bots see where you aim. Gain
## 0.8 of look pitch, total bend capped at 1.0 rad (~57 deg) so a
## full 89 deg look-down does not fold the torso in half; each bone
## takes one third. Sign verified by measurement in
## test/test_animation_layers.gd (head displacement vs toe forward).
const AIM_PITCH_GAIN := 0.8
const AIM_PITCH_MAX := 1.0 # rad, total across the 3 spine bones
## Lean: spine roll up to 12 deg total over the same 3 bones (§3),
## damped toward the input target at LEAN_RATE/s.
const LEAN_MAX_RAD := 0.20944 # 12 deg
const LEAN_RATE := 8.0
## Hit-reaction flinch: additive, 0.15 s envelope (§3).
const FLINCH_SECS := 0.15
const FLINCH_PITCH_RAD := 0.12 # torso jerk at envelope peak
const FLINCH_ROLL_RAD := 0.06
## Hand IK (§3): left hand to Foregrip, right to Grip; left IK is
## disabled during reload/inspect and re-enabled with a 0.1 s blend.
const IK_BLEND_SECS := 0.1
const IK_CCD_ITERS := 12
## Reload/swap/knife/grenade OneShot hold caps: the retargeted rifle
## clips are 2.0 s; the game actions are shorter, so the OneShot is
## faded out when the action ends instead of masking the next pose.
const KNIFE_HOLD_SECS := 0.6
const GRENADE_HOLD_SECS := 0.9

## Every explicit blend/fade/xfade time in the tree, by name — the
## §10 "no default blend times" test asserts every OneShot/transition
## in the built tree carries one of these values (and > 0, except the
## documented Start zero). Blend2 branches (ADS/crouch/prone) are
## rate-driven: ADS_LERP_RATE / CROUCH_LERP_RATE / PRONE_BLEND_RATE.
## --- WZ pack (Patrick 2026-12-16): profile-driven timings ---
## scripts/wz_animation_profile.gd owns the target durations/fades;
## BlendEngine exposes them in the transition table so the driver
## keeps one source of truth. Slide/prone-entry fades keep their
## measured values above (diag4 / Stream J evidence); every other
## transient fade below is the profile value.
# (Literal copies of the profile values — GDScript consts cannot
# index another class's const dictionary; test_wz_profile asserts
# these stay equal to WZAnimationProfile.TRANSITIONS.)
const WZ_SPRINT_ENTER := {"duration": 0.62, "fade_in": 0.10, "fade_out": 0.14}
const WZ_SPRINT_STOP := {"duration": 0.78, "fade_in": 0.08, "fade_out": 0.18}
const WZ_WALK_TO_SPRINT := {"duration": 0.46, "fade_in": 0.09, "fade_out": 0.12}
const WZ_PIVOT_90 := {"duration": 0.42, "fade_in": 0.08, "fade_out": 0.12}
const WZ_PIVOT_180 := {"duration": 0.62, "fade_in": 0.10, "fade_out": 0.16}
const WZ_CROUCH_ENTER := {"duration": 0.38, "fade_in": 0.10, "fade_out": 0.12}
const WZ_CROUCH_EXIT := {"duration": 0.34, "fade_in": 0.10, "fade_out": 0.12}
const WZ_JUMP_START := {"duration": 0.22, "fade_in": 0.08, "fade_out": 0.10}
const WZ_JUMP_LAND_LIGHT := {"duration": 0.34, "fade_in": 0.08, "fade_out": 0.12}
const WZ_JUMP_LAND_HEAVY := {"duration": 0.58, "fade_in": 0.10, "fade_out": 0.18}
const WZ_DIVE := {"duration": 0.92, "fade_in": 0.14, "fade_out": 0.20}
const ADS_SMOOTH_TIME := 0.10 # smooth_damp time reaching ~full ADS inside the profile ads_enter duration (0.18 s)

const TRANSITION_TIMES := {
	"fire_in": FADE_IN_FIRE,
	"action_in": FADE_IN_ACTION,
	"reload_in": FADE_IN_RELOAD,
	"action_out": FADE_OUT_ACTION,
	"transient_in": FADE_IN_TRANSIENT,
	"transient_out": FADE_OUT_TRANSIENT,
	"mantle_in": FADE_IN_MANTLE,
	"mantle_out": FADE_OUT_MANTLE,
	"heavy_in": FADE_IN_HEAVY,
	"prone_entry_in": FADE_IN_PRONE_ENTRY,
	"xfade_death": XFADE_DEATH,
	"xfade_lying": XFADE_LYING,
	"xfade_getup": XFADE_GETUP,
	"xfade_start": XFADE_START,
	"wz_sprint_enter_in": WZ_SPRINT_ENTER["fade_in"],
	"wz_sprint_enter_out": WZ_SPRINT_ENTER["fade_out"],
	"wz_sprint_stop_in": WZ_SPRINT_STOP["fade_in"],
	"wz_sprint_stop_out": WZ_SPRINT_STOP["fade_out"],
	"wz_walk_to_sprint_in": WZ_WALK_TO_SPRINT["fade_in"],
	"wz_walk_to_sprint_out": WZ_WALK_TO_SPRINT["fade_out"],
	"wz_pivot_90_in": WZ_PIVOT_90["fade_in"],
	"wz_pivot_90_out": WZ_PIVOT_90["fade_out"],
	"wz_pivot_180_in": WZ_PIVOT_180["fade_in"],
	"wz_pivot_180_out": WZ_PIVOT_180["fade_out"],
	"wz_crouch_enter_in": WZ_CROUCH_ENTER["fade_in"],
	"wz_crouch_enter_out": WZ_CROUCH_ENTER["fade_out"],
	"wz_crouch_exit_in": WZ_CROUCH_EXIT["fade_in"],
	"wz_crouch_exit_out": WZ_CROUCH_EXIT["fade_out"],
	"wz_jump_start_in": WZ_JUMP_START["fade_in"],
	"wz_jump_start_out": WZ_JUMP_START["fade_out"],
	"wz_jump_land_light_in": WZ_JUMP_LAND_LIGHT["fade_in"],
	"wz_jump_land_light_out": WZ_JUMP_LAND_LIGHT["fade_out"],
	"wz_jump_land_heavy_in": WZ_JUMP_LAND_HEAVY["fade_in"],
	"wz_jump_land_heavy_out": WZ_JUMP_LAND_HEAVY["fade_out"],
	"wz_dive_in": WZ_DIVE["fade_in"],
	"wz_dive_out": WZ_DIVE["fade_out"],
	"slide_to_crouch_out": CROUCH_HEIGHT_PLANS["slide_to_crouch"]["fade_out"],
	"slide_to_stand_out": CROUCH_HEIGHT_PLANS["slide_to_stand"]["fade_out"],
}

## Ease a blend vector toward its target at the damping rate.
static func damp_vector(current: Vector2, target: Vector2, delta: float) -> Vector2:
	return current.move_toward(target, LOCOMOTION_DAMP_RATE * delta)

## Effective native speed of the clip the 2D space is playing at blend
## position `v`: the magnitude of the blend vector, floored at the first
## moving native and capped at the fastest point. On the forward axis
## this reproduces the old 1D _blended_native exactly (native = speed
## within [0.98, 8.85]); for strafe/diagonal it is the magnitude of the
## mixed clip, so step matching (rate = speed / native) stays ~1.0.
static func blended_native_2d(v: Vector2) -> float:
	if v.length() < 0.01:
		return FIRST_MOVING_NATIVE
	# Top native in the blend direction: forward run 2.51, back
	# run-back 2.17, strafe fast-run 2.75 (mirrored pair). Beyond the hull the
	# nearest clip holds, so native caps at the direction's top and
	# step-match rate (speed / native) rises instead of feet sliding.
	var dir: Vector2 = v.normalized()
	# Weighted by component share (divide by |x|+|y|) so a diagonal
	# ray caps near the diagonal clips' native (~2.51 run / ~2.17
	# back-run) instead of the sum of both axes (~3.58, feet slide).
	var top: float = (absf(dir.x) * FAST_STRAFE_RIGHT_NATIVE + maxf(dir.y, 0.0) * RUN_NATIVE + maxf(-dir.y, 0.0) * RUN_BACK_NATIVE) \
		/ maxf(absf(dir.x) + absf(dir.y), 0.001)
	return clampf(v.length(), FIRST_MOVING_NATIVE, maxf(top, FIRST_MOVING_NATIVE))


## Step-match native for the hip locomotion rate: inside the hull
## the blend magnitude (gait mix, rate ~1); beyond the hull the
## CONTACT native of the direction's top clip (see above), so the
## stance ankle plants at game speed instead of skating. The rate
## target step at the hull edge is smoothed by the caller's
## RATE_SMOOTH_TIME spring, same as every other rate change.
static func step_match_native_2d(v: Vector2) -> float:
	if v.length() < 0.01:
		return FIRST_MOVING_NATIVE
	var dir: Vector2 = v.normalized()
	var top_stride: float = (absf(dir.x) * FAST_STRAFE_RIGHT_NATIVE + maxf(dir.y, 0.0) * RUN_NATIVE + maxf(-dir.y, 0.0) * RUN_BACK_NATIVE) \
		/ maxf(absf(dir.x) + absf(dir.y), 0.001)
	if v.length() <= top_stride:
		return clampf(v.length(), FIRST_MOVING_NATIVE, top_stride)
	var top_contact: float = (absf(dir.x) * FAST_STRAFE_CONTACT_NATIVE + maxf(dir.y, 0.0) * RUN_CONTACT_NATIVE + maxf(-dir.y, 0.0) * RUN_BACK_CONTACT_NATIVE) \
		/ maxf(absf(dir.x) + absf(dir.y), 0.001)
	return maxf(top_contact, FIRST_MOVING_NATIVE)

## Signed direction change between two body-local move directions
## (x = strafe/right, y = forward), radians in [-PI, PI]; 0 when
## either direction is (near) zero — no steering info, no pivot.
## Positive = turning toward the character's LEFT (forward->right
## is -PI/2; character_animation's pivot side read relies on this).
## Drives pivot /
## sprint-stop-variant decisions and the timeline audit.
static func direction_change(prev_dir: Vector2, dir: Vector2) -> float:
	if prev_dir.length() < 0.01 or dir.length() < 0.01:
		return 0.0
	var a := prev_dir.normalized()
	var b := dir.normalized()
	return atan2(a.x * b.y - a.y * b.x, a.dot(b))

## Direction helper for the crouch/prone BlendSpace2Ds: given blend
## points [[clip, Vector2 native pos], ...] (centre at origin) and a
## move direction, the native speed of the blend hull in that
## direction (ray vs point polygon). Blend position is then
## dir * min(speed, native) — inside the hull, on the measured
## natives — and timescale = speed / native (capped by the caller),
## so the stance foot/hand plants instead of sliding at rate 1.
static func direction_native(points: Array, dir: Vector2) -> float:
	if dir.length() < 0.01:
		return 0.0
	var d := dir.normalized()
	var ring: Array[Vector2] = []
	for point in points:
		var pos: Vector2 = point[1]
		if pos.length() > 0.001:
			ring.append(pos)
	if ring.is_empty():
		return 0.0
	ring.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		return atan2(a.y, a.x) < atan2(b.y, b.x))
	# Ray vs hull edge in the sector containing d.
	for i in range(ring.size()):
		var a: Vector2 = ring[i]
		var b: Vector2 = ring[(i + 1) % ring.size()]
		var edge := b - a
		var denom := d.x * edge.y - d.y * edge.x
		if absf(denom) < 0.000001:
			continue
		var t := (a.x * edge.y - a.y * edge.x) / denom
		var u := (a.x * d.y - a.y * d.x) / denom
		if t > 0.0 and u >= -0.001 and u <= 1.001:
			return t
	# Fallback: nearest point projection.
	var best := 0.0
	for pos in ring:
		best = maxf(best, pos.dot(d))
	return best

## BlendSpace2D position (Vector2 param) for a body-local velocity
## vector against measured-native points: direction preserved,
## magnitude clamped to the hull native in that direction.
static func blend_position_for_velocity(points: Array, velocity: Vector2) -> Vector2:
	var speed := velocity.length()
	if speed < 0.01:
		return Vector2.ZERO
	var dir := velocity / speed
	return dir * minf(speed, direction_native(points, dir))

## The OneShot exit request the engine issues for every transient exit.
## ABORT is never used: it cuts in one frame (diag4). FADE_OUT blends
## back over the node's fadeout_time.
static func exit_request() -> int:
	return AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT

## Make a clip loop. The imported locomotion clips all ship with
## loop_mode == LOOP_NONE (diag11: every clip, 0) — so a BlendSpace
## playing them holds the FINAL POSE after one playthrough (~0.5 s of
## running) and the legs freeze mid-gait at 125.94 deg while the body
## keeps moving on script velocity: a sliding mannequin. The tree calls
## this for every clip in a CONTINUOUS blend space (locomotion, crouch,
## ADS) at build time. OneShot clips (jump/slide/dive/mantle/fire/
## reload) and Dead are deliberately NOT looped: a OneShot plays once
## and fades out, and Dead must HOLD the fallen pose, not fall again.
static func make_looping(anim: Animation) -> void:
	if anim != null:
		anim.loop_mode = Animation.LOOP_LINEAR

## --- Motion-matching principles (Epic Game Animation Sample, principles
## only — no Epic clips/assets; Patrick 2026-12-13) ---
## True motion matching searches a pose database each frame for the frame
## best matching current pose + past/future trajectory. We have a
## BlendSpace, not a database, so the lightweight equivalent:
##  1. TRAJECTORY PREDICTION: extrapolate where the velocity vector is
##     heading over a short horizon from its recent change (accel), so
##     transitions anticipate stops/starts/turns instead of reacting late.
##  2. POSE SELECTION: score candidate blend positions (current, target,
##     predicted, and the BlendSpace points) by pose continuity (distance
##     from current blend = pose pop cost) + trajectory match (distance
##     to predicted future). Pick the lowest-cost candidate as this
##     frame's goal — the database search, over our candidate set.
##  3. POSE WARPING: orientation warp = damp rate rises with turn angle
##     (body reorients faster into a turn, slower straight); stride warp
##     = step rate scaled by predicted/current speed ratio so feet match
##     where speed is GOING, bounded so it never blurs/slides badly.
const MM_HORIZON := 0.25 # s of trajectory lookahead
const MM_POSE_WEIGHT := 1.0 # continuity cost weight
const MM_TRAJ_WEIGHT := 1.6 # future-trajectory match weight
const MM_TURN_WARP_GAIN := 1.5 # extra damp rate at 90+ deg turn
const MM_STRIDE_WARP_MIN := 0.85
const MM_STRIDE_WARP_MAX := 1.18

## Predicted velocity vector after MM_HORIZON, from current + accel
## (accel estimated by caller from target change). Clamped to tac speed.
static func predict_trajectory(current: Vector2, accel: Vector2) -> Vector2:
	var future: Vector2 = current + accel * MM_HORIZON
	return future.limit_length(7.0)

## Score a candidate blend position: lower is better.
static func pose_cost(candidate: Vector2, current: Vector2, predicted: Vector2) -> float:
	return MM_POSE_WEIGHT * candidate.distance_to(current) \
		+ MM_TRAJ_WEIGHT * candidate.distance_to(predicted)

## Motion-matching step: choose best candidate, warp-damp toward it.
## Returns the new blend vector.
static func motion_match_step(current: Vector2, target: Vector2, accel: Vector2, delta: float) -> Vector2:
	var predicted: Vector2 = predict_trajectory(target, accel)
	var best: Vector2 = target
	var best_cost: float = pose_cost(target, current, predicted)
	var candidates: Array = [current, predicted]
	for entry in LOCOMOTION_POINTS_2D:
		candidates.append(entry[1])
	for cand in candidates:
		var c: Vector2 = cand
		# BlendSpace points are pose anchors, not goals: only consider
		# them when they lie between current and target (transition
		# stepping-stones), never as detours away from the trajectory.
		if c != current and c != predicted:
			if c.distance_to(target) > current.distance_to(target) + 0.01:
				continue
		var cost: float = pose_cost(c, current, predicted)
		if cost < best_cost:
			best_cost = cost
			best = c
	# Orientation warp: turn angle between current and target direction
	# scales the damp rate (reorient fast into turns, ease straight).
	var rate: float = LOCOMOTION_DAMP_RATE
	if current.length() > 0.5 and target.length() > 0.5:
		var cosang: float = clampf(current.normalized().dot(target.normalized()), -1.0, 1.0)
		var turn: float = acos(cosang) # 0 straight .. PI reversal
		rate *= 1.0 + MM_TURN_WARP_GAIN * clampf(turn / (PI * 0.5), 0.0, 1.0)
	# Never stall short of target: if best is current (continuity won)
	# but target is far, still creep toward target.
	var goal: Vector2 = best
	if goal == current and current.distance_to(target) > 0.05:
		goal = target
	return current.move_toward(goal, rate * delta)

## Stride warp: scale step rate by predicted/current speed so cadence
## anticipates accel/decel. Bounded; 1.0 when steady.
static func stride_warp(speed: float, predicted_speed: float) -> float:
	if speed < 0.5:
		return 1.0
	return clampf(predicted_speed / speed, MM_STRIDE_WARP_MIN, MM_STRIDE_WARP_MAX)

## --- Unreal-style damped blending (Patrick 2026-12-13: current version
## "feels glitchy in game" — adapt the Unreal blending principles) ---
## UE AnimGraph / Motion Matching never steps blend parameters with a
## linear move_toward: that starts/stops blend velocity INSTANTLY, so
## pose velocity pops at every transition start/end (measured here:
## strafe reversal 69 deg/frame joint step, sprint->strafe 40).
## FMath::SmoothDamp is a critically damped spring: blend velocity
## ramps in and out, no pop at either end, never overshoots.
const BLEND_SMOOTH_TIME := 0.16 # s to reach target blend (UE band 0.1-0.2)
const RATE_SMOOTH_TIME := 0.12 # timescale (phase velocity) smoothing
const AMOUNT_SMOOTH_TIME := 0.14 # Blend2 amounts (ADS/tac/hold/crouch)

## Critically damped spring toward target (Vector2). Returns
## [new_value, new_velocity]; caller keeps the velocity state.
static func smooth_damp_vec(current: Vector2, velocity: Vector2, target: Vector2, smooth_time: float, delta: float) -> Array:
	var omega: float = 2.0 / maxf(smooth_time, 0.0001)
	var x: float = omega * delta
	var expf: float = 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var change: Vector2 = current - target
	var temp: Vector2 = (velocity + change * omega) * delta
	var new_vel: Vector2 = (velocity - temp * omega) * expf
	var out: Vector2 = target + (change + temp) * expf
	# Never overshoot past the target (UE SmoothDamp guarantee).
	if (target - current).dot(out - target) > 0.0:
		out = target
		new_vel = Vector2.ZERO
	return [out, new_vel]

## Scalar version. Returns [new_value, new_velocity].
static func smooth_damp(current: float, velocity: float, target: float, smooth_time: float, delta: float) -> Array:
	var omega: float = 2.0 / maxf(smooth_time, 0.0001)
	var x: float = omega * delta
	var expf: float = 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var change: float = current - target
	var temp: float = (velocity + change * omega) * delta
	var new_vel: float = (velocity - temp * omega) * expf
	var out: float = target + (change + temp) * expf
	if (target - current) * (out - target) > 0.0:
		out = target
		new_vel = 0.0
	return [out, new_vel]

## Motion-matching step with damped blend velocity: same candidate
## selection + orientation warp as motion_match_step, but the blend
## vector springs toward the goal instead of move_toward. Turn warp
## shortens smooth_time (reorient faster into turns). Returns
## [new_blend, new_velocity].
static func motion_match_step_smooth(current: Vector2, velocity: Vector2, target: Vector2, accel: Vector2, delta: float) -> Array:
	var predicted: Vector2 = predict_trajectory(target, accel)
	var best: Vector2 = target
	var best_cost: float = pose_cost(target, current, predicted)
	var candidates: Array = [current, predicted]
	for entry in LOCOMOTION_POINTS_2D:
		candidates.append(entry[1])
	for cand in candidates:
		var c: Vector2 = cand
		if c != current and c != predicted:
			if c.distance_to(target) > current.distance_to(target) + 0.01:
				continue
		var cost: float = pose_cost(c, current, predicted)
		if cost < best_cost:
			best_cost = cost
			best = c
	var goal: Vector2 = best
	if goal == current and current.distance_to(target) > 0.05:
		goal = target
	var smooth_time: float = BLEND_SMOOTH_TIME
	if current.length() > 0.5 and target.length() > 0.5:
		var cosang: float = clampf(current.normalized().dot(target.normalized()), -1.0, 1.0)
		var turn: float = acos(cosang)
		if turn > PI * 0.4:
			# Reversal: UE plays a pivot/turn clip; we have none, so
			# blend THROUGH idle slowly — a fast reversal flips the
			# BlendSpace triangulation and pops the thigh (measured
			# 77 deg/frame). Longer smooth time = pivot read.
			smooth_time *= 2.2
		else:
			smooth_time /= 1.0 + MM_TURN_WARP_GAIN * clampf(turn / (PI * 0.5), 0.0, 1.0)
	return smooth_damp_vec(current, velocity, goal, smooth_time, delta)

## --- WZ pack helpers (profile delegation, no competing system) ---

## Profile stride-rate clamp (0.72-1.65). Applied where the clip
## native is near game speed; the standing locomotion step-match
## keeps GameConfig.STEP_RATE_MAX because measured natives
## (run 2.51 m/s vs sprint 5.5 / tac 7.0) need rate ~2.2-2.8 to
## plant the stance foot — capping at 1.65 would trade cadence
## for 1.4 m/s foot skating, the worse acceptance failure.
## See docs/wz-animation-coverage.md.
static func wz_stride_rate(world_speed: float, native_speed: float) -> float:
	return WZAnimationProfile.stride_rate(world_speed, native_speed)

## Profile direction damping (exponential, response 10/s) for
## blend-position vectors that are not already spring-damped.
static func wz_damp_direction(current: Vector2, target: Vector2, delta: float) -> Vector2:
	return WZAnimationProfile.damp_vector(current, target, WZAnimationProfile.DIRECTION_BLEND_RESPONSE, delta)

## Full-body ownership priority (WZ doc section 5).
static func wz_priority(state: String) -> int:
	return WZAnimationProfile.priority_of(state)

static func wz_can_interrupt(active_state: String, new_state: String) -> bool:
	return WZAnimationProfile.can_interrupt(active_state, new_state)

## Torso bank target from yaw rate + speed, capped at the profile
## MAX_BANK_RADIANS (~11.5 deg). Caller adds the strafe term and
## damps at BANK_RESPONSE.
static func wz_bank_target(yaw_rate: float, speed: float) -> float:
	return WZAnimationProfile.bank_target(yaw_rate, speed)
