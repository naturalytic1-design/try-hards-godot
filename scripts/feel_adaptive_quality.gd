## FeelAdaptiveQuality — Low/Med/High profiles + adaptive scaling.
##
## Graphics Quality and Frame Rate are SEPARATE settings (CODM
## playbook §8: a steady 40–60 FPS beats a spiky 120). One profile
## table rules every cost a level controls, end to end:
##   world viewport AA (none available: MSAA banned, FXAA is a
##   Compatibility no-op — see SCREEN_AA_LEVELS) + 3D render
##   scale, sun shadows (baked off, atlas caps), FPV SubViewport MSAA +
##   3D render scale (the viewmodel is a second full-screen render —
##   at native res + MSAA it can cost as much fill as the world),
##   CPU-particle budgets (EffectsManager pool amounts), TPS hand-IK
##   quality per distance-LOD tier (WorldModel/HandIKDriver), and
##   the animation-rate label. main._apply_settings() is the single
##   wiring point; consumers read profile_for()/current_level.
##
## Adaptive scaling is frame-TIME based (feed_frame): real frame
## milliseconds in ~1 s windows, judged on p95/p99 against the frame
## budget (1000/target_fps), not average FPS — an average hides the
## hitches the player feels. PERF EMERGENCY 2026-12-23 (flagship
## 8 FPS on v0.5.2): step DOWN on the FIRST bad window (p95 over
## 1.35x budget = under ~44 FPS at a 60 target, or p99 over 2.2x;
## catastrophic p95 over 2.5x drops to Low at once), step UP only
## after 6 consecutive windows with p95 under 0.80x budget AND 30 s
## since the last change, never above the player's saved level
## (ceiling). Down fast, up slow: a slideshow is worse than a
## minute at Medium. main feeds MENU as well as PLAYING, so a
## menu/lobby slideshow steps down before DEPLOY, not after.
## The budget target is capped at panel refresh (effective_target_fps).
## The band between holds and resets the good streak, so the level
## cannot oscillate around one threshold. A 1.5 s step-down
## cooldown and a short spawn grace window stop one hitch (or
## the bot-spawn stagger) ratcheting the session down. Session
## only: nothing here saves; the saved level is the player's.
## evaluate() (average-FPS) is kept for its existing tests/callers.
class_name FeelAdaptiveQuality
extends RefCounted
const GraphicsAAA := preload("res://scripts/graphics_aaa.gd")

const STEP_DOWN_FPS := 45.0 # legacy evaluate() rule
const STEP_UP_WINDOWS := 3 # legacy evaluate() rule
const SHADOW_DISTANCES := [40.0, 50.0, 60.0] # Low/Med/High, capped 2026-12-23 (was 45/50/80; sun is baked, this only bounds any dynamic caster range on a 56x36 m map)
const ANIMATION_RATES := [2, 1, 0] # Low/Med/High: 2 = quarter rate, 0 = full
# Per-level rendering profile (2019 low-end phone is the Medium target):
# world 3D render scale 0.50/0.70/0.85 is the fill-rate lever; the sun
# is baked (below), so no tier pays a shadow-map pass.
# BLACK-SCREEN FIX 2026-12-17 (Patrick: APK 45c3c77 blank, sound OK):
# MSAA + 3D scaling in gl_compatibility on Android/Mali is a known
# broken path (Godot #126228: MSAA with internal 3D buffer leaks/
# fails on Mali; transparent SubViewport + scaling can composite
# opaque black). The perf batch was the first build applying VM
# scaling (0.8) + world MSAA together. Safe path: no MSAA, scale
# 1.0 on BOTH viewports at every level. Shadows/particles/IK
# profiles still scale. Do not re-enable without a phone test.
const MSAA_LEVELS := [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED]
# Screen-space AA audit (WZ feel pass 2026-12-21): with MSAA banned
# by the Mali lesson above, world edges have NO anti-aliasing at any
# tier — and FXAA cannot fix it here. FXAA/SMAA/TAA do not exist in
# the Compatibility renderer (Forward+/Mobile only; Godot 3D
# antialiasing docs), and FSR 1.0 scaling is likewise a no-op:
# verified 2026-12-21 by render probe on Godot 4.7.2 Compatibility
# (FXAA on/off and FSR/bilinear at 0.5 scale produced byte-identical
# frames). Setting SCREEN_SPACE_AA_FXAA would be a placebo, so the
# profile pins DISABLED explicitly. Real options, both needing a
# Mali phone test first (do not reintroduce blind): world-only
# MSAA 2x at High/native scale (VM stays MSAA-off), or a custom
# FXAA canvas shader (full-screen copy on a tile GPU, canvas-order
# risk vs HUD/VM). Until then render scale + anisotropy carry it.
const SCREEN_AA_LEVELS := [Viewport.SCREEN_SPACE_AA_DISABLED,
	Viewport.SCREEN_SPACE_AA_DISABLED, Viewport.SCREEN_SPACE_AA_DISABLED]
# CODM top-5 (2026-12-19): world-only resolution scaling is the
# biggest low-end lever. VM stays 1.0 + MSAA off everywhere (the
# Dec 17 Mali black-screen path was transparent VM scaling+MSAA);
# world viewport scaling with no MSAA is the safe half. Phone
# verdict still required before calling it proven on Mali.
const RENDER_SCALES := [0.50, 0.70, 0.85] # world 3D only; HUD native. PERF EMERGENCY 2026-12-23: High is no longer native 1.0 (flagship QHD native + SSAO/glow + native VM = 8 FPS); 0.85 keeps the crisp read at ~28% fewer pixels. Player render-res override can still pin 1.0 explicitly.
# Bilinear is the ONLY 3D scaling mode at every tier: FSR 1.0 is a
# Compatibility no-op (byte-identical probe, see SCREEN_AA_LEVELS),
# so no FSR knob is exposed anywhere. Pinned in apply_level.
const SCALING_3D_MODES := [Viewport.SCALING_3D_MODE_BILINEAR,
	Viewport.SCALING_3D_MODE_BILINEAR, Viewport.SCALING_3D_MODE_BILINEAR]
# Texture tier (world viewport only), lod-sharpen-dec23: Patrick's
# CODM read is far-soft / close-sharp — that is natural mip
# selection + anisotropy, NOT a global bias. The old [1.0, 0.5, 0]
# bias sampled a coarser mip at EVERY distance, so even close
# containers/ground were soft on Low/Medium. Now Low keeps half a
# mip (bandwidth floor, 0.50 render scale hides it), Medium is
# unbiased (close sharp, far mips down naturally), High is -0.25
# (quarter-mip sharper far read; anisotropy 4x contains the
# shimmer, High has the bandwidth). The VM viewport stays 0.0 at
# every tier (gun textures are the FPV read). PBR map/anisotropy
# tiering for registered materials lives in GraphicsAAA.apply_level
# (anisotropic Medium+ since lod-sharpen-dec23); this bias covers
# every other texture.
const TEXTURE_MIPMAP_BIAS := [0.5, 0.0, -0.25]
# SUN BAKED (Patrick 2026-12-20: "Bake the sun cuz the game is
# not smooth"): dynamic directional shadows OFF on every tier.
# Static sun-shadow footprints + contact AO are baked into one
# mesh (GraphicsAAA.add_static_gi); characters ground on blob
# shadows; the sun itself stays as a shadowless directional so
# sun-side/shade-side diffuse contrast is unchanged. No shadow
# map re-render, no cascade split blending, no atlas sampling.
const SHADOWS_ON := [false, false, false]
const SHADOW_MODES := [DirectionalLight3D.SHADOW_ORTHOGONAL,
	DirectionalLight3D.SHADOW_ORTHOGONAL,
	DirectionalLight3D.SHADOW_ORTHOGONAL] # unused: sun baked
const SHADOW_ATLAS_SIZES := [256, 256, 256] # unused: sun baked, keep atlas tiny
const POSITIONAL_ATLAS_SIZES := [256, 256, 256] # no positional shadow lights today (every omni is shadowless); cap tiny like the directional atlas so one added later cannot silently allocate 2048
const SOFT_SHADOW_QUALITY := [RenderingServer.SHADOW_QUALITY_HARD,
	RenderingServer.SHADOW_QUALITY_HARD,
	RenderingServer.SHADOW_QUALITY_HARD] # unused: sun baked
# FPV SubViewport (CoD viewmodel): transparent full-screen second
# render — at native res it can cost as much fill as the world.
# PERF EMERGENCY 2026-12-23: VM scales by tier like the world.
# The Dec 17 black-screen path was MSAA + scaling together on
# Mali; MSAA and screen-AA stay OFF at every tier here, bilinear
# only, transparent_bg kept. Still needs the flagship phone
# verdict: if the gun composites black, revert this one line to
# [1.0, 1.0, 1.0] and keep every other cap.
const VM_MSAA_LEVELS := [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED]
const VM_RENDER_SCALES := [0.60, 0.75, 0.85]
const VM_POSITIONAL_ATLAS := 256 # fill omni casts no shadow; cap anyway
# CPU particles per burst (EffectsManager pools: 6 spark / 4 death /
# 4 smoke / 3 cloud / 2 burst / 4 footstep). Worst-case live totals
# across ALL pools: Low 140, Medium 206, High 266 (cap 320 in
# EffectsManager incl. flash pool). Capped 2026-12-23 from
# 168/258/336 — CPU-simulated particles are main-thread cost on
# the same frame the GPU is already missing. Spark/death (hit
# feedback) keep the largest share; smoke/cloud/burst take the cut.
const PARTICLE_SPARK := [5, 8, 10]
const PARTICLE_DEATH := [10, 14, 18]
const PARTICLE_SMOKE := [5, 7, 10]
const PARTICLE_CLOUD := [10, 14, 18]
const PARTICLE_BURST := [6, 10, 12]
const PARTICLE_FOOTSTEP := [2, 3, 4]
# TPS hand-IK quality by WorldModel LOD tier [close, mid, far]:
# 2 = full CCD (12 iters), 1 = reduced (4 iters), 0 = off (the
# authored clip pose carries the hands; at 32 m+ a hand is a few
# pixels). The owner never LODs, so own shadow hands stay full.
const IK_BY_LOD := [[2, 0, 0], [2, 1, 0], [2, 2, 1]]
# CODM low-quality cuts: shells/decals die first, readability stays.
const DECALS_ON := [false, true, true]
const CASINGS_ON := [false, true, true]

## Level last applied via apply_level (Medium until main applies
## settings). Distance-LOD consumers (WorldModel IK) read this so a
## tier change mid-match uses the live level without a signal web.
static var current_level := 1

# --- Frame-time adaptive state ---------------------------------------
const WINDOW_MS := 1000.0 # judge ~1 s of frames at a time (was 2 s: at 8 FPS the rescue took ~4 s+)
const WINDOW_MIN_FRAMES := 8 # at 8 FPS a 1 s window holds 8 frames; 20 made the window 2.5 s exactly when it mattered
const DOWN_P95_FACTOR := 1.35 # p95 > 1.35x budget: step down
const DOWN_P99_FACTOR := 2.2 # p99 > 2.2x budget: hitchy, step down
const UP_P95_FACTOR := 0.80 # p95 < 0.80x budget counts as good (real headroom, not borderline)
const UP_P99_FACTOR := 1.2
const UP_WINDOWS := 6 # consecutive good windows before stepping up (slow up)
const DOWN_COOLDOWN_S := 1.5 # no second step-down inside this (short: still-bad must keep falling)
const DOWN_BAD_WINDOWS := 1 # PERF EMERGENCY: first bad 1 s window steps down. p95 over a full second is not one hitch (a single clamped spike cannot move p95 at 30+ frames); waiting for a second window was 2 s of slideshow. Catastrophic p95 (>2.5x budget) drops straight to Low.
const UP_MIN_INTERVAL_S := 30.0 # no step-up inside this after a change (slow up)
const SAMPLE_CLAMP_MS := 250.0 # one loading hitch cannot poison p99

var _good_windows := 0 # legacy evaluate() streak
var _samples: Array[float] = []
var _window_ms := 0.0
var _grace_s := 0.0
var _cooldown_s := 0.0
var _since_change_s := 1e9
var _up_streak := 0
var _bad_streak := 0 # consecutive bad windows (sustained step-down)
var _ceiling := 2
## Readouts from the last judged window (tests + diagnostics).
var last_p95_ms := 0.0
var last_p99_ms := 0.0
var windows_evaluated := 0
var bad_streak := 0 # mirror of _bad_streak after last window
var level_changes := 0

func reset() -> void:
	_good_windows = 0

## Start (or restart) frame-time adaptation for a match/session.
## `ceiling` is the player's saved level: adaptation may recover
## toward it after a step-down but never above it. `grace_s`
## ignores the spawn/loading seconds at match start.
func reset_adaptive(ceiling: int, grace_s: float = 0.75) -> void: # short grace: spawn stagger is ~0.5 s, a longer blind window delays the rescue
	_ceiling = clampi(ceiling, 0, 2)
	_grace_s = grace_s
	_samples.clear()
	_window_ms = 0.0
	_cooldown_s = 0.0
	_since_change_s = 1e9
	_up_streak = 0
	_bad_streak = 0
	windows_evaluated = 0
	level_changes = 0

## Player changed the saved level: adaptation ceiling follows.
func set_ceiling(ceiling: int) -> void:
	_ceiling = clampi(ceiling, 0, 2)
	_up_streak = 0
	_bad_streak = 0

## Feed one real frame time; returns the level to run (unchanged
## unless a window just judged a step). Caller applies + re-runs
## its settings path only when the return differs from `level`.
func feed_frame(frame_ms: float, level: int, target_fps: int) -> int:
	level = clampi(level, 0, 2)
	var dt_s := clampf(frame_ms, 0.0, SAMPLE_CLAMP_MS) / 1000.0
	_since_change_s += dt_s
	_cooldown_s = maxf(0.0, _cooldown_s - dt_s)
	if _grace_s > 0.0:
		_grace_s -= dt_s
		return level
	_samples.append(clampf(frame_ms, 0.0, SAMPLE_CLAMP_MS))
	_window_ms += _samples[_samples.size() - 1]
	if _window_ms < WINDOW_MS or _samples.size() < WINDOW_MIN_FRAMES:
		return level
	var budget := 1000.0 / maxf(1.0, float(target_fps))
	last_p95_ms = percentile(_samples, 0.95)
	last_p99_ms = percentile(_samples, 0.99)
	_samples.clear()
	_window_ms = 0.0
	windows_evaluated += 1
	var bad := last_p95_ms > budget * DOWN_P95_FACTOR \
		or last_p99_ms > budget * DOWN_P99_FACTOR
	var good := last_p95_ms < budget * UP_P95_FACTOR \
		and last_p99_ms < budget * UP_P99_FACTOR
	if bad:
		_up_streak = 0
		_bad_streak += 1
		bad_streak = _bad_streak
		# Sustained rule: a normal step-down needs DOWN_BAD_WINDOWS
		# consecutive bad windows. Catastrophic load skips the wait.
		var catastrophic := last_p95_ms > budget * 2.5 # ~24 FPS vs a 60 target: straight to Low, do not spend a window at Medium
		if level > 0 and _cooldown_s <= 0.0 \
				and (catastrophic or _bad_streak >= DOWN_BAD_WINDOWS):
			_cooldown_s = DOWN_COOLDOWN_S
			_since_change_s = 0.0
			level_changes += 1
			_bad_streak = 0
			bad_streak = 0
			# Catastrophic (Patrick 2026-12-19: 12-15 fps vs a 60
			# target = p95 >3x budget): drop straight to Low in
			# one window instead of spending ~10 s of slideshow
			# stepping Medium first.
			if catastrophic:
				return 0
			return level - 1
		return level
	if good:
		_bad_streak = 0
		_up_streak += 1
		if level < _ceiling and _up_streak >= UP_WINDOWS \
				and _since_change_s >= UP_MIN_INTERVAL_S:
			_up_streak = 0
			_since_change_s = 0.0
			level_changes += 1
			return level + 1
	else:
		_up_streak = 0 # hysteresis band: hold, streaks broken
		_bad_streak = 0
	return level

## Nearest-rank percentile of frame samples (pure, testable).
static func percentile(samples: Array[float], q: float) -> float:
	if samples.is_empty():
		return 0.0
	var sorted := samples.duplicate()
	sorted.sort()
	return sorted[clampi(int(q * float(sorted.size() - 1) + 0.5),
		0, sorted.size() - 1)]

## Legacy average-FPS verdict (kept; feed_frame is the live path).
func evaluate(avg_fps: float, level: int, target_fps: int) -> int:
	level = clampi(level, 0, 2)
	if avg_fps < STEP_DOWN_FPS and level > 0:
		_good_windows = 0
		return level - 1
	if avg_fps >= float(target_fps) * 0.95 and level < 2:
		_good_windows += 1
		if _good_windows >= STEP_UP_WINDOWS:
			_good_windows = 0
			return level + 1
	else:
		_good_windows = 0
	return level

## Shadow distance (m) for a level: Low 40, Medium 50, High 60 (capped).
static func shadow_distance_for(level: int) -> float:
	return SHADOW_DISTANCES[clampi(level, 0, 2)]

## TPS hand-IK quality (0 off / 1 reduced / 2 full) for a graphics
## level at a WorldModel distance-LOD tier (0 close / 1 mid / 2 far).
static func ik_quality_for(level: int, lod_tier: int) -> int:
	return IK_BY_LOD[clampi(level, 0, 2)][clampi(lod_tier, 0, 2)]

## The full profile for a level (pure data, testable). Every cost a
## level controls is in this one dictionary — no side tables.
static func profile_for(level: int) -> Dictionary:
	var l := clampi(level, 0, 2)
	return {
		"msaa": MSAA_LEVELS[l],
		"screen_aa": SCREEN_AA_LEVELS[l],
		"render_scale": RENDER_SCALES[l],
		"scaling_3d_mode": SCALING_3D_MODES[l],
		"texture_mipmap_bias": TEXTURE_MIPMAP_BIAS[l],
		"shadows": SHADOWS_ON[l],
		"shadow_mode": SHADOW_MODES[l],
		"shadow_distance": SHADOW_DISTANCES[l],
		"shadow_atlas": SHADOW_ATLAS_SIZES[l],
		"positional_atlas": POSITIONAL_ATLAS_SIZES[l],
		"soft_shadow_quality": SOFT_SHADOW_QUALITY[l],
		"animation_rate": ANIMATION_RATES[l],
		"vm_msaa": VM_MSAA_LEVELS[l],
		"vm_render_scale": VM_RENDER_SCALES[l],
		"particle_spark": PARTICLE_SPARK[l],
		"particle_death": PARTICLE_DEATH[l],
		"particle_smoke": PARTICLE_SMOKE[l],
		"particle_cloud": PARTICLE_CLOUD[l],
		"particle_burst": PARTICLE_BURST[l],
		"particle_footstep": PARTICLE_FOOTSTEP[l],
		"particle_total": 6 * PARTICLE_SPARK[l] + 4 * PARTICLE_DEATH[l] \
			+ 4 * PARTICLE_SMOKE[l] + 3 * PARTICLE_CLOUD[l] \
			+ 2 * PARTICLE_BURST[l] + 4 * PARTICLE_FOOTSTEP[l],
		"ik_by_lod": IK_BY_LOD[l].duplicate(),
		"decals": DECALS_ON[l],
		"casings": CASINGS_ON[l],
		# Post stack (GraphicsAAA.apply_level is the applier; these
		# mirror it so the profile is the one testable contract):
		# SSAO + glow are full-screen multi-pass, High opt-in only.
		# Default start is Medium max, so both are OFF by default.
		"ssao": l >= 2,
		"glow": l >= 2,
		"occlusion": false, # CPU-rasterises occluders/frame; merged static map leaves it nothing to cull — off at every tier (was High on)
	}

## Effective world render scale: player override wins over tier.
static func render_scale_for(level: int, override: float = 0.0) -> float:
	if override > 0.0:
		return clampf(override, 0.4, 1.0)
	return RENDER_SCALES[clampi(level, 0, 2)]

## Apply one graphics level to the live scene, all runtime-safe:
## world viewport AA pins (MSAA/screen-AA off) + 3D scale + positional atlas, sun shadow
## on/off + cascades + distance, atlas + soft-filter quality, and
## (when passed) the FPV SubViewport's MSAA + 3D scale and the
## EffectsManager particle budget. `shadow_distance_override` > 0
## is the player's manual slider (used when adaptive is off); -1
## lets the level rule. Returns the animation-rate label.
static func apply_level(level: int, sun: DirectionalLight3D,
		viewport: Viewport = null, shadow_distance_override: float = -1.0,
		vm_viewport: Viewport = null, effects: Node = null,
		render_scale_override: float = 0.0) -> int:
	var l := clampi(level, 0, 2)
	current_level = l
	GraphicsAAA.apply_level(l) # post stack tiers with the profile
	var profile := profile_for(l)
	if viewport != null:
		# Occlusion culling CPU-rasterises occluders every frame;
		# the static map is merged per-material now, so there is
		# almost nothing left for it to cull. OFF at every tier
		# (2026-12-23: High had it on — pure CPU cost on the
		# flagship that hit 8 FPS).
		viewport.use_occlusion_culling = false
		viewport.msaa_3d = profile["msaa"]
		viewport.screen_space_aa = profile["screen_aa"]
		viewport.scaling_3d_mode = profile["scaling_3d_mode"] # bilinear, every tier (FSR is a Compatibility no-op)
		viewport.texture_mipmap_bias = profile["texture_mipmap_bias"]
		# Phase 8 render-res slider: a player override (0.4-1.0)
		# beats the tier scale and survives adaptive tier steps;
		# 0 = AUTO, the tier rules exactly as before.
		viewport.scaling_3d_scale = clampf(render_scale_override, 0.4, 1.0) \
			if render_scale_override > 0.0 else profile["render_scale"]
		viewport.positional_shadow_atlas_size = profile["positional_atlas"]
	if vm_viewport != null:
		vm_viewport.msaa_3d = profile["vm_msaa"]
		vm_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED # transparent VM: keep off the black-screen path
		vm_viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vm_viewport.texture_mipmap_bias = 0.0 # FPV gun textures stay sharp
		vm_viewport.scaling_3d_scale = profile["vm_render_scale"]
		vm_viewport.positional_shadow_atlas_size = VM_POSITIONAL_ATLAS
		if vm_viewport is SubViewport:
			(vm_viewport as SubViewport).transparent_bg = true
		# Viewmodel lights: 3 per-pixel lights over the gun.
		# Low = key only, Medium = key+fill, High = all.
		var rim := vm_viewport.find_child("ViewmodelRim", true, false) as Light3D
		if rim != null:
			rim.visible = l >= 2
		var vm_fill := vm_viewport.find_child("ViewmodelFill", true, false) as Light3D
		if vm_fill != null:
			vm_fill.visible = l >= 1
	if effects != null and effects.has_method("set_graphics_level"):
		effects.call("set_graphics_level", l)
	if sun != null:
		# SkyFill is a second full-screen directional light.
		# shade-dec22: Medium keeps it — the ambient it was
		# supposedly baked into measured BLACK on shade sides
		# (sky ambient dead in Compatibility, see graphics_aaa),
		# so Medium shade was RGB 0. Low still drops it (weakest
		# GPU) and runs on flat colour ambient instead.
		var fill := sun.get_parent().find_child("SkyFill", false, false) as DirectionalLight3D \
			if sun.get_parent() != null else null
		if fill != null:
			fill.visible = l >= 1
		sun.shadow_enabled = profile["shadows"]
		sun.directional_shadow_mode = profile["shadow_mode"]
		sun.directional_shadow_max_distance = shadow_distance_override \
			if shadow_distance_override > 0.0 else profile["shadow_distance"]
	RenderingServer.directional_shadow_atlas_set_size(profile["shadow_atlas"], true)
	RenderingServer.directional_soft_shadow_filter_set_quality(
		profile["soft_shadow_quality"])
	RenderingServer.positional_soft_shadow_filter_set_quality(
		profile["soft_shadow_quality"])
	return profile["animation_rate"]

## Animation LOD for a level: Low 2 (quarter rate), Medium 1 (half), High 0 (full).
static func animation_rate_for(level: int) -> int:
	return ANIMATION_RATES[clampi(level, 0, 2)]

## CODM device tiering: first-launch auto-select from RAM/cores/GPU
## (+ display size). Ancient/software GPUs force Low (CODM blocklist
## behaviour, degrade not refuse); <=4 GB RAM or <=4 cores Low;
## everything else Medium. PERF EMERGENCY 2026-12-23: auto-select
## NEVER returns High. A flagship (12 GB, strong GPU, QHD panel)
## auto-started High = native render + SSAO/glow + 2K textures +
## occlusion + native viewmodel and ran 8 FPS on v0.5.2. High is
## now a player opt-in in Settings (adaptive ceiling follows the
## saved choice); the safe default start is Medium max — 0.70
## render scale, SSAO/glow off, 1K texture tier, capped particles.
## Caps below still apply regardless of RAM:
## a weak tile GPU in an 8 GB phone must not start at native res +
## SSAO/glow (the old rule let RAM alone promote it to High), an
## unknown device (RAM/GPU probe failed) caps at Medium instead of
## defaulting to High, and a >3.2 MP panel caps at Medium under
## 8 GB. Adaptive scaling can still step up toward the player's
## saved level if the device proves it; it just does not start
## there. `display_megapixels` 0 = unknown (no cap).
const GPU_FORCE_LOW := ["mali-400", "mali-450", "adreno (tm) 3",
	"adreno 3", "powervr sgx", "sgx 5", "vivante", "llvmpipe",
	"swiftshader", "mali-t6", "mali-t7"]
# Weak-but-playable tile GPUs: cap Medium, and Low at <=6 GB RAM.
const GPU_CAP_MEDIUM := ["mali-g51", "mali-g52", "mali-g71",
	"mali-g72", "adreno (tm) 5", "adreno 5", "adreno (tm) 61",
	"adreno 61", "powervr rogue", "powervr ge8", "img ge8"]

static func auto_level_for(ram_gb: float, cores: int, gpu: String,
		display_megapixels: float = 0.0) -> int:
	var g := gpu.to_lower()
	for bad in GPU_FORCE_LOW:
		if bad in g:
			return 0
	if ram_gb > 0.0 and ram_gb <= 4.0:
		return 0
	if cores > 0 and cores <= 4:
		return 0
	var level := 1 # Medium max by default (see header); High is opt-in only
	for weak in GPU_CAP_MEDIUM:
		if weak in g:
			# Weak tile GPU at phone RAM sizes starts Low;
			# adaptive can step back up if it holds budget.
			if ram_gb > 0.0 and ram_gb <= 6.0:
				return 0
			level = mini(level, 1)
			break
	# Probe failed (no RAM figure or no adapter name): never
	# assume a flagship. Medium + adaptive is the safe start.
	if ram_gb <= 0.0 or g.is_empty():
		level = mini(level, 1)
	# Big panel, modest RAM: fill-bound even at Medium scale on a
	# weak GPU — the weak-GPU rule above already drops those to Low.
	if display_megapixels > 3.2 and ram_gb > 0.0 and ram_gb < 8.0:
		level = mini(level, 1)
	return mini(level, 1) # belt-and-braces: no path auto-starts High

## Live device probe for auto_level_for (first run only). Logs the
## inputs + verdict so a phone report can be matched to its tier.
static func detect_auto_level() -> int:
	var ram_gb := 0.0
	var mem := OS.get_memory_info()
	if mem.has("physical"):
		ram_gb = float(mem["physical"]) / 1073741824.0
	var gpu := RenderingServer.get_video_adapter_name()
	var screen := DisplayServer.screen_get_size()
	var megapixels := float(screen.x * screen.y) / 1000000.0
	var level := auto_level_for(ram_gb, OS.get_processor_count(),
		gpu, megapixels)
	print("[TryHards] Startup device tier: level %d (RAM %.1f GB, %d cores, GPU '%s', screen %dx%d)" % [
		level, ram_gb, OS.get_processor_count(), gpu, screen.x, screen.y])
	return level

## Frame budget target for adaptive judging: the player's frame
## cap, but never above the panel refresh — a 120 cap on a 60 Hz
## screen has an unreachable 8.3 ms budget and would ratchet the
## tier to Low for a display limit, not a GPU limit. Refresh
## <= 0 (probe failed / headless) leaves the cap as-is.
static func effective_target_fps(frame_rate: int, refresh_hz: float) -> int:
	if refresh_hz <= 0.0:
		return maxi(1, frame_rate)
	return clampi(mini(frame_rate, int(round(refresh_hz))), 1, 240)

## Frame cap actually applied to Engine.max_fps: the player's
## frame-rate setting clamped to the panel refresh. A 120 setting
## on a 60 Hz panel must not run the CPU/GPU uncapped chasing
## frames the display cannot show (heat + throttling, then the
## adaptive scaler pays for it). Same clamp the adaptive budget
## uses, so cap and judging can never disagree.
static func fps_cap_for(frame_rate: int, refresh_hz: float) -> int:
	return effective_target_fps(frame_rate, refresh_hz)

## Is this fps good enough to hold the target (no step-down)?
static func holds_target(avg_fps: float) -> bool:
	return avg_fps >= STEP_DOWN_FPS
